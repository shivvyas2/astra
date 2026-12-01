import { requireAdmin } from "@/lib/admin/guard";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { sponsorStats } from "@/lib/admin/sponsor";
import { listCampaigns } from "@/lib/sponsor/campaigns";
import { allCopy } from "@/lib/sponsor/copyStore";
import { defaultsFor, type Copy } from "@/lib/sponsor/copy";
import { DICTIONARIES } from "@/lib/i18n/dictionaries";
import { LOCALES, type Locale } from "@/lib/i18n/config";
import { STAT_RANGES } from "@/lib/sponsor/campaign";
import { SponsorAdminView } from "@/components/admin/views/SponsorAdminView";

export default async function AdminSponsor({ searchParams }: { searchParams: Promise<Record<string, string | undefined>> }) {
  await requireAdmin();
  const sp = await searchParams;
  const db = createAdminSupabase();
  const [{ rows, ready }, wording] = await Promise.all([listCampaigns(db), allCopy(db)]);
  const defaults = Object.fromEntries(LOCALES.map((l) => [l, defaultsFor(DICTIONARIES[l].sponsor)])) as Record<Locale, Copy>;
  const days = STAT_RANGES.includes(Number(sp.days)) ? Number(sp.days) : 30;
  // Only an ad that exists: the daily card, or one of the cards in the list.
  const ad = sp.ad === "daily" || rows.some((r) => `c:${r.id}` === sp.ad) ? sp.ad! : "all";
  const stats = await sponsorStats(db, days, new Date(), ad);
  return <SponsorAdminView rows={rows} ready={ready} status={sp} stats={stats} copy={wording.copy} copyReady={wording.ready} defaults={defaults} />;
}
