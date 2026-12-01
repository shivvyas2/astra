import "server-only";
import { rows, utcDayStart, DAY_MS, type AdminDb } from "./stats";
import type { SponsorStats } from "./types";

type Ev = { day: string; kind: string; placement: string; product: string | null; user_id: string | null; country: string | null; rating: string | null; created_at: string };

/** Which ad an event belongs to: a card sent from the dashboard ("c:<id>"), or the daily one. */
export const adOf = (product: string | null) => (product?.startsWith("c:") ? product : "daily");

/**
 * Only one ad's events. Views and taps name their ad. A hide or an answer does
 * not, so it goes to the ad that person had last seen.
 */
export function forAd<T extends Pick<Ev, "kind" | "product" | "user_id" | "created_at">>(events: T[], ad: string): T[] {
  if (ad === "all") return events;
  const seen = new Map<string, T[]>();
  for (const e of events) if (e.kind === "view" && e.user_id) seen.set(e.user_id, [...(seen.get(e.user_id) ?? []), e]);
  return events.filter((e) => {
    if (e.kind === "view" || e.kind === "click") return adOf(e.product) === ad;
    const before = (seen.get(e.user_id ?? "") ?? []).filter((v) => v.created_at <= e.created_at).sort((a, b) => b.created_at.localeCompare(a.created_at))[0];
    return before ? adOf(before.product) === ad : false;
  });
}

/** How the sponsor card is doing: seen, tapped, hidden, and what people said, for every ad or one. Admins are left out. */
export async function sponsorStats(db: AdminDb, daysIn = 30, now = new Date(), ad = "all"): Promise<SponsorStats> {
  const days = Math.min(365, Math.max(1, Math.floor(daysIn)));
  const since = new Date(utcDayStart(now).getTime() - (days - 1) * DAY_MS).toISOString().slice(0, 10);
  const [events, admins] = await Promise.all([
    rows<Ev>(db, "sponsor_events", "day, kind, placement, product, user_id, country, rating, created_at", (q) => q.gte("day", since)),
    rows<{ user_id: string }>(db, "admins", "user_id"),
  ]);
  const staff = new Set(admins.map((a) => a.user_id));
  const ev = forAd(events.filter((e) => !e.user_id || !staff.has(e.user_id)), ad);
  const of = (kind: string) => ev.filter((e) => e.kind === kind);
  const people = (list: Ev[]) => new Set(list.filter((e) => e.user_id).map((e) => e.user_id)).size;
  const views = of("view"), clicks = of("click");
  const tally = (list: Ev[], key: (e: Ev) => string) => {
    const m = new Map<string, number>();
    for (const e of list) m.set(key(e), (m.get(key(e)) ?? 0) + 1);
    return m;
  };
  const by = (key: (e: Ev) => string) => {
    const v = tally(views, key), c = tally(clicks, key);
    return [...new Set([...v.keys(), ...c.keys()])]
      .map((k) => ({ key: k, views: v.get(k) ?? 0, clicks: c.get(k) ?? 0 }))
      .sort((a, b) => b.clicks - a.clicks || b.views - a.views);
  };
  const series: SponsorStats["series"] = [];
  for (let t = Date.parse(since); t <= utcDayStart(now).getTime(); t += DAY_MS) {
    const day = new Date(t).toISOString().slice(0, 10);
    series.push({ day, views: views.filter((e) => e.day === day).length, clicks: clicks.filter((e) => e.day === day).length });
  }
  const ratings = tally(of("feedback"), (e) => e.rating ?? "");
  return {
    days,
    ad,
    views: views.length,
    viewers: people(views),
    clicks: clicks.length,
    clickers: people(clicks),
    ctr: views.length ? clicks.length / views.length : null,
    hides: of("hide").length,
    feedback: { useful: ratings.get("useful") ?? 0, fine: ratings.get("fine") ?? 0, annoying: ratings.get("annoying") ?? 0 },
    byPlacement: by((e) => e.placement),
    byProduct: by((e) => e.product ?? "credit"),
    byCountry: by((e) => (e.country === "US" ? "US" : e.country ? "Elsewhere" : "Unknown")),
    series,
  };
}
