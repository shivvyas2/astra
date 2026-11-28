import "server-only";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { isMissingRelation } from "@/lib/usage/record";
import { parseCampaign, type Campaign, type CampaignInput } from "./campaign";

export { parseCampaign };
export type { Campaign, CampaignInput };

const COLS = "id, brand, headline, body, button, link, image, audience, live, ends_at, created_at";

/** The card everyone sees instead of the daily one, if an admin has sent one. */
export async function liveCampaign(): Promise<Campaign | null> {
  try {
    const { data, error } = await createAdminSupabase()
      .from("sponsor_campaigns")
      .select(COLS)
      .eq("live", true)
      .or(`ends_at.is.null,ends_at.gt.${new Date().toISOString()}`)
      .order("created_at", { ascending: false })
      .limit(1);
    if (error) {
      if (!isMissingRelation(error)) console.error("sponsor campaign not read", error);
      return null;
    }
    return (data?.[0] as Campaign | undefined) ?? null;
  } catch {
    return null;
  }
}

export async function campaignById(id: string): Promise<Campaign | null> {
  if (!/^[0-9a-f-]{36}$/.test(id)) return null;
  const { data } = await createAdminSupabase().from("sponsor_campaigns").select(COLS).eq("id", id).maybeSingle();
  return (data as Campaign | null) ?? null;
}

export type CampaignRow = Campaign & { views: number; viewers: number; taps: number };

/** Every campaign, newest first, with how it did. */
export async function listCampaigns(db: ReturnType<typeof createAdminSupabase>): Promise<{ rows: CampaignRow[]; ready: boolean }> {
  const { data, error } = await db.from("sponsor_campaigns").select(COLS).order("created_at", { ascending: false }).limit(50);
  if (error) return { rows: [], ready: !isMissingRelation(error) };
  const list = (data ?? []) as Campaign[];
  const ids = list.map((c) => `c:${c.id}`);
  const { data: ev } = ids.length
    ? await db.from("sponsor_events").select("kind, product, user_id").in("product", ids).in("kind", ["view", "click"]).limit(50_000)
    : { data: [] };
  const rows = list.map((c) => {
    const mine = (ev ?? []).filter((e) => e.product === `c:${c.id}`);
    const views = mine.filter((e) => e.kind === "view");
    return { ...c, views: views.length, viewers: new Set(views.map((e) => e.user_id ?? "anon")).size, taps: mine.filter((e) => e.kind === "click").length };
  });
  return { rows, ready: true };
}
