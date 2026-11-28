"use server";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { requireAdmin } from "@/lib/admin/guard";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { parseCampaign } from "@/lib/sponsor/campaign";

const back = (q: string) => redirect(`/admin/sponsor?${q}`);

/** Saved as a draft: nobody sees it until Go live. */
export async function saveCampaign(form: FormData) {
  const user = await requireAdmin();
  const parsed = parseCampaign(form);
  if (!parsed.ok) back(`error=${encodeURIComponent(parsed.error)}`);
  else {
    const { data, error } = await createAdminSupabase().from("sponsor_campaigns").insert({ ...parsed.value, created_by: user.id }).select("id").single();
    if (error) back(`error=${encodeURIComponent("Not saved: " + error.message)}`);
    else back(`saved=${data.id}`);
  }
}

/** Sends it to everyone. Only one is live at a time. */
export async function goLive(form: FormData) {
  await requireAdmin();
  const id = String(form.get("id"));
  const db = createAdminSupabase();
  await db.from("sponsor_campaigns").update({ live: false }).eq("live", true).neq("id", id);
  await db.from("sponsor_campaigns").update({ live: true }).eq("id", id);
  revalidatePath("/admin/sponsor");
  back("live=1");
}

/** Back to the daily BeanSocks card. */
export async function stopCampaign(form: FormData) {
  await requireAdmin();
  await createAdminSupabase().from("sponsor_campaigns").update({ live: false }).eq("id", String(form.get("id")));
  revalidatePath("/admin/sponsor");
  back("stopped=1");
}

export async function deleteCampaign(form: FormData) {
  await requireAdmin();
  await createAdminSupabase().from("sponsor_campaigns").delete().eq("id", String(form.get("id"))).eq("live", false);
  revalidatePath("/admin/sponsor");
  back("deleted=1");
}
