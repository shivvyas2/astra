import "server-only";
import { DateTime } from "luxon";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { isMissingRelation } from "@/lib/usage/record";
import { isAdminId } from "@/lib/admin/api";
import { liveCampaign } from "./campaigns";
import type { Campaign } from "./campaign";
import { DAY_PRODUCT, shopUrl, SPONSOR, type Placement, type SponsorCard } from "./brand";
import { isRegular, REGULAR } from "./regular";

type Kind = "view" | "click" | "hide" | "feedback";
export type Rating = "useful" | "fine" | "annoying";
export const RATINGS: Rating[] = ["useful", "fine", "annoying"];

/** Never throws, and a second view the same day is simply not counted again. */
export async function recordSponsor(e: { kind: Kind; placement: string; product?: string | null; userId?: string | null; country?: string | null; rating?: Rating }): Promise<void> {
  try {
    const { error } = await createAdminSupabase()
      .from("sponsor_events")
      .insert({ kind: e.kind, placement: e.placement, product: e.product ?? null, user_id: e.userId ?? null, country: (e.country ?? "").slice(0, 2) || null, rating: e.rating ?? null });
    if (error && error.code !== "23505" && !isMissingRelation(error)) console.error("sponsor event not recorded", error);
  } catch (err) {
    console.error("sponsor event not recorded", err);
  }
}

/** Ask once, half an hour after a tap; or once after a week of seeing it without one. */
export const ASK = { afterClickMinutes: 30, afterViewDays: 7 } as const;
/** How long the card stays away. */
export const QUIET_DAYS = { hide: 7, annoying: 30 } as const;

export type SponsorEvent = { kind: Kind; created_at: string; rating: string | null; day: string };

/** What one person sees now. Null when they asked not to see it. */
export function decide(args: { events: SponsorEvent[]; country: string | null; weekday: number; placement: Placement; now?: Date; campaign?: Campaign | null }): SponsorCard | null {
  const now = (args.now ?? new Date()).getTime();
  const ago = (iso: string) => (now - Date.parse(iso)) / 86_400_000;
  const last = (kind: Kind) => args.events.filter((e) => e.kind === kind).sort((a, b) => b.created_at.localeCompare(a.created_at))[0];
  const feedback = last("feedback");
  const hide = last("hide");
  if (hide && ago(hide.created_at) < QUIET_DAYS.hide) return null;
  if (feedback?.rating === "annoying" && ago(feedback.created_at) < QUIET_DAYS.annoying) return null;

  // The question comes on the person's own screens, never on a public page.
  if (args.placement !== "tool" && !feedback) {
    const click = last("click");
    if (click && (now - Date.parse(click.created_at)) / 60_000 >= ASK.afterClickMinutes) return { kind: "ask", brand: SPONSOR.name, clicked: true };
    const days = new Set(args.events.filter((e) => e.kind === "view").map((e) => e.day)).size;
    if (!click && days >= ASK.afterViewDays) return { kind: "ask", brand: SPONSOR.name, clicked: false };
  }

  // Where they are now, from their connection: someone born in India who
  // lives in the US can buy, and is told so.
  const shipsHere = (SPONSOR.ships as readonly string[]).includes((args.country ?? "").toUpperCase());
  if (args.placement === "profile") return { kind: "credit", brand: SPONSOR.name, url: SPONSOR.site };
  // A card an admin sent from the dashboard takes the daily one's place.
  const c = args.campaign;
  if (c && (c.audience === "everyone" || (args.country ?? "").toUpperCase() === "US")) {
    return { kind: "campaign", id: c.id, brand: c.brand, headline: c.headline, body: c.body, button: c.button, url: c.link, image: c.image };
  }
  const day = DAY_PRODUCT[args.weekday] ?? DAY_PRODUCT[7];
  const product = SPONSOR.products.find((p) => p.id === day.product) ?? SPONSOR.products[0];
  return { kind: "product", product, weekday: args.weekday, planet: day.planet, colour: day.colour, url: shopUrl(product, args.placement), code: SPONSOR.code, brand: SPONSOR.name, shipsHere };
}

/** One person's history with the card. Empty when signed out or before the migration. */
export async function eventsOf(userId: string | null): Promise<SponsorEvent[]> {
  if (!userId) return [];
  try {
    const since = DateTime.utc().minus({ days: 60 }).toISO();
    const { data, error } = await createAdminSupabase()
      .from("sponsor_events")
      .select("kind, created_at, rating, day")
      .eq("user_id", userId)
      .gte("created_at", since)
      .order("created_at", { ascending: false })
      .limit(200);
    return error ? [] : ((data ?? []) as SponsorEvent[]);
  } catch {
    return [];
  }
}

/** Whether this person is a regular (lib/sponsor/regular.ts). False when unknown. */
export async function isRegularUser(userId: string | null): Promise<boolean> {
  if (!userId) return false;
  try {
    const since = DateTime.utc().minus({ days: REGULAR.windowDays }).toISO();
    const { data, error } = await createAdminSupabase()
      .from("messages")
      .select("created_at, conversations!inner(user_id)")
      .eq("conversations.user_id", userId)
      .eq("role", "user")
      .gte("created_at", since)
      .order("created_at", { ascending: false })
      .limit(REGULAR.rowCap);
    return error ? false : isRegular((data ?? []).map((r) => String(r.created_at)));
  } catch {
    return false;
  }
}

/** The weekday where the card is read: the sponsor's day in the US, India's elsewhere. */
export const weekdayFor = (country: string | null) => DateTime.now().setZone(country?.toUpperCase() === "US" ? "America/New_York" : "Asia/Kolkata").weekday;

/** The card for a request, counted as seen. */
export async function cardFor(args: { userId: string | null; country: string | null; placement: Placement }): Promise<SponsorCard | null> {
  if (!SPONSOR.live && !(args.userId && (await isAdminId(createAdminSupabase(), args.userId)))) return null;
  const [events, campaign, regular] = await Promise.all([eventsOf(args.userId), liveCampaign(), isRegularUser(args.userId)]);
  // Regulars get no card; Profile's one-line credit to the sponsor stays.
  if (regular && args.placement !== "profile") return null;
  const card = decide({ events, country: args.country, weekday: weekdayFor(args.country), placement: args.placement, campaign });
  const product = card?.kind === "product" ? card.product.id : card?.kind === "campaign" ? `c:${card.id}` : null;
  if (card && card.kind !== "ask") await recordSponsor({ kind: "view", placement: args.placement, product, userId: args.userId, country: args.country });
  return card;
}
