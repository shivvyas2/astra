import { requireAdmin } from "@/lib/admin/guard";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { listCampaigns } from "@/lib/sponsor/campaigns";
import { SponsorAdminView } from "@/components/admin/views/SponsorAdminView";

export default async function AdminSponsor({ searchParams }: { searchParams: Promise<Record<string, string | undefined>> }) {
  await requireAdmin();
  const sp = await searchParams;
  const { rows, ready } = await listCampaigns(createAdminSupabase());
  return <SponsorAdminView rows={rows} ready={ready} status={sp} />;
}
