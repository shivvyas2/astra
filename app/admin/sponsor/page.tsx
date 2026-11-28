import { requireAdmin } from "@/lib/admin/guard";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { listCampaigns } from "@/lib/sponsor/campaigns";
import { allCopy } from "@/lib/sponsor/copyStore";
import { defaultsFor, type Copy } from "@/lib/sponsor/copy";
import { DICTIONARIES } from "@/lib/i18n/dictionaries";
import { LOCALES, type Locale } from "@/lib/i18n/config";
import { SponsorAdminView } from "@/components/admin/views/SponsorAdminView";

export default async function AdminSponsor({ searchParams }: { searchParams: Promise<Record<string, string | undefined>> }) {
  await requireAdmin();
  const sp = await searchParams;
  const db = createAdminSupabase();
  const [{ rows, ready }, wording] = await Promise.all([listCampaigns(db), allCopy(db)]);
  const defaults = Object.fromEntries(LOCALES.map((l) => [l, defaultsFor(DICTIONARIES[l].sponsor)])) as Record<Locale, Copy>;
  return <SponsorAdminView rows={rows} ready={ready} status={sp} copy={wording.copy} copyReady={wording.ready} defaults={defaults} />;
}
