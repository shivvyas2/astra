import { notFound } from "next/navigation";
import { requireAdmin } from "@/lib/admin/guard";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { adminConversation } from "@/lib/admin/stats";
import { teamMessages } from "@/lib/admin/teamMessage";
import { TranscriptView } from "@/components/admin/views/TranscriptView";

export default async function AdminTranscript({ params, searchParams }: { params: Promise<{ id: string }>; searchParams: Promise<{ sent?: string }> }) {
  await requireAdmin();
  const { id } = await params;
  const db = createAdminSupabase();
  const data = await adminConversation(db, id);
  if (!data) notFound();
  return <TranscriptView data={data} sent={(await searchParams).sent} history={await teamMessages(db, data.conversation.userId)} />;
}
