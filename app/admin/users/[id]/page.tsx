import { notFound } from "next/navigation";
import { requireAdmin } from "@/lib/admin/guard";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { adminUserDetail } from "@/lib/admin/stats";
import { userLimitsState } from "@/lib/admin/limits";
import { plusState } from "@/lib/admin/plus";
import { teamMessages } from "@/lib/admin/teamMessage";
import { UserView } from "@/components/admin/views/UserView";

export default async function AdminUser({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>;
  searchParams: Promise<{ tab?: string; reset?: string; login_link?: string; limits?: string; plus?: string; setup?: string; sent?: string }>;
}) {
  await requireAdmin();
  const { id } = await params;
  const db = createAdminSupabase();
  const [d, limits, plus, auth, reminded, history] = await Promise.all([
    adminUserDetail(db, id),
    userLimitsState(db, id),
    plusState(db, id),
    db.auth.admin.getUserById(id),
    db.from("signup_reminders").select("sent_at").eq("user_id", id).maybeSingle(),
    teamMessages(db, id),
  ]);
  if (!d) notFound();
  const a = auth.data?.user;
  // Signed up by email and never entered the code: the card that reaches them.
  const unconfirmed =
    a?.email && !a.email_confirmed_at && !a.phone_confirmed_at
      ? { codeSentAt: a.confirmation_sent_at ?? null, reminderSentAt: (reminded.data?.sent_at as string | undefined) ?? null }
      : undefined;
  return <UserView d={d} sp={await searchParams} limits={limits} plus={plus} unconfirmed={unconfirmed} history={history} />;
}
