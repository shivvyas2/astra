"use server";
import { redirect } from "next/navigation";
import { headers } from "next/headers";
import { createServerSupabase } from "@/lib/supabase/server";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { isAdminUser, requireAdmin } from "@/lib/admin/guard";
import { parseLimit, saveLimits, saveUserLimits } from "@/lib/admin/limits";
import { grantPlus, isGrantDuration, revokePlus } from "@/lib/admin/plus";
import { parseTeamMessage, sendTeamMessage } from "@/lib/admin/teamMessage";
import { ApnsClient } from "@/lib/push/apns";
import { pushToUserDevices } from "@/lib/push/devices";
import { birthDetailsEmail, reminderEmail, resetInviteEmail, runSignupReminders, sendWithResend } from "@/lib/auth/reminders";

// Generate a one-time login link for a user (impersonate for testing) WITHOUT
// their password. Open it in a private window to sign in as that user.
export async function generateLoginLink(formData: FormData) {
  await requireAdmin();
  const email = String(formData.get("email"));
  const userId = String(formData.get("user_id"));
  const origin = (await headers()).get("origin") ?? "";
  const admin = createAdminSupabase();
  const { data } = await admin.auth.admin.generateLink({
    type: "magiclink",
    email,
    options: { redirectTo: `${origin}/app` },
  });
  const link = data?.properties?.action_link ?? "";
  redirect(`/admin/users/${userId}?login_link=${encodeURIComponent(link)}`);
}

// Admin-triggered password reset: emails them a link to /forgot-password,
// where they ask for a code in their own browser and choose a new password.
// A code sent from here could not be used: the code screen needs a cookie only
// their browser holds. We never see or store the password itself.
export async function sendPasswordReset(formData: FormData) {
  await requireAdmin();
  const email = String(formData.get("email"));
  const userId = String(formData.get("user_id"));
  const why = await sendWithResend(email, resetInviteEmail());
  redirect(`/admin/users/${userId}?${why ? `setup=${why === "no key" ? "nokey" : "failed"}` : "reset=1"}`);
}

export async function adminSignIn(formData: FormData) {
  const supabase = await createServerSupabase();
  const { data, error } = await supabase.auth.signInWithPassword({
    email: String(formData.get("email")),
    password: String(formData.get("password")),
  });
  if (error || !data.user) return redirect(`/admin/login?error=${encodeURIComponent(error?.message ?? "Login failed")}`);
  if (!(await isAdminUser(data.user.id))) {
    await supabase.auth.signOut();
    return redirect("/admin/login?error=Not+authorized");
  }
  redirect("/admin");
}

export async function adminSignOut() {
  const supabase = await createServerSupabase();
  await supabase.auth.signOut();
  redirect("/admin/login");
}

// The daily limits (lib/usage/limits.ts). Blank is "no limit". A bad value
// comes back as ?limits=invalid rather than saving half the form.
export async function updateLimits(formData: FormData) {
  const user = await requireAdmin();
  const readingsPerDay = parseLimit(formData.get("readings_per_day"), "readings");
  const usdPerUserDay = parseLimit(formData.get("usd_per_user_day"), "usd");
  const usdAllUsersDay = parseLimit(formData.get("usd_all_users_day"), "usd");
  if (readingsPerDay === undefined || usdPerUserDay === undefined || usdAllUsersDay === undefined) {
    redirect("/admin?limits=invalid#limits");
  }
  await saveLimits(createAdminSupabase(), { readingsPerDay, usdPerUserDay, usdAllUsersDay }, user.id);
  redirect("/admin?limits=saved#limits");
}

// One user's overrides. Blank uses the default; both blank removes the override.
export async function updateUserLimits(formData: FormData) {
  const user = await requireAdmin();
  const userId = String(formData.get("user_id"));
  const readingsPerDay = parseLimit(formData.get("readings_per_day"), "readings");
  const usdPerUserDay = parseLimit(formData.get("usd_per_user_day"), "usd");
  if (readingsPerDay === undefined || usdPerUserDay === undefined) {
    redirect(`/admin/users/${userId}?limits=invalid`);
  }
  await saveUserLimits(createAdminSupabase(), userId, { readingsPerDay, usdPerUserDay }, user.id);
  redirect(`/admin/users/${userId}?limits=saved`);
}

// Grant or extend Plus by hand (lib/admin/plus.ts). No App Store purchase.
export async function grantUserPlus(formData: FormData) {
  await requireAdmin();
  const userId = String(formData.get("user_id"));
  const duration = formData.get("duration");
  if (!isGrantDuration(duration)) redirect(`/admin/users/${userId}?plus=invalid#plus`);
  const result = await grantPlus(createAdminSupabase(), userId, duration);
  redirect(`/admin/users/${userId}?plus=${result}#plus`);
}

export async function revokeUserPlus(formData: FormData) {
  await requireAdmin();
  const userId = String(formData.get("user_id"));
  const result = await revokePlus(createAdminSupabase(), userId);
  redirect(`/admin/users/${userId}?plus=${result}#plus`);
}

// People who signed up by email and never entered the code (lib/auth/reminders.ts).

/** Emails one person the "finish setting up" note now, even if they had it before. */
export async function sendSetupReminder(formData: FormData) {
  await requireAdmin();
  const userId = String(formData.get("user_id"));
  const db = createAdminSupabase();
  const { data } = await db.auth.admin.getUserById(userId);
  const u = data?.user;
  if (!u?.email) redirect(`/admin/users/${userId}?setup=failed`);
  if (u.email_confirmed_at) redirect(`/admin/users/${userId}?setup=already`);
  const why = await sendWithResend(u.email, reminderEmail());
  if (why) redirect(`/admin/users/${userId}?setup=${why === "no key" ? "nokey" : "failed"}`);
  await db.from("signup_reminders").upsert({ user_id: userId, sent_at: new Date().toISOString() });
  redirect(`/admin/users/${userId}?setup=sent`);
}

/** Emails someone whose account works but who never entered birth details. They cannot open Alerts yet, so a note would not reach them. */
export async function sendBirthDetailsEmail(formData: FormData) {
  await requireAdmin();
  const userId = String(formData.get("user_id"));
  const db = createAdminSupabase();
  const [{ data }, profile] = await Promise.all([
    db.auth.admin.getUserById(userId),
    db.from("birth_profiles").select("user_id").eq("user_id", userId).maybeSingle(),
  ]);
  if (profile.data) redirect(`/admin/users/${userId}?setup=hasdetails`);
  if (profile.error || !data?.user?.email) redirect(`/admin/users/${userId}?setup=failed`);
  const why = await sendWithResend(data.user.email, birthDetailsEmail());
  redirect(`/admin/users/${userId}?setup=${why === "no key" ? "nokey" : why ? "failed" : "detailssent"}`);
}

/**
 * Marks the email as confirmed without a code, so they can sign in with their
 * password straight away. Only for someone you have heard from at that
 * address: it skips the proof that they own it.
 */
export async function confirmEmailNow(formData: FormData) {
  await requireAdmin();
  const userId = String(formData.get("user_id"));
  const { error } = await createAdminSupabase().auth.admin.updateUserById(userId, { email_confirm: true });
  redirect(`/admin/users/${userId}?setup=${error ? "failed" : "confirmed"}`);
}

/** Emails everyone still waiting who has not had the note yet, without the 48-hour wait. */
export async function remindAllUnconfirmed() {
  await requireAdmin();
  const run = await runSignupReminders(createAdminSupabase(), { minAgeHours: 0 });
  const result = !run.available ? "unavailable" : run.dryRun ? "nokey" : `${run.sent}-${run.failed}`;
  redirect(`/admin/users?stage=signed_up&reminded=${result}`);
}

/** Sends one person a note from the team (lib/admin/teamMessage.ts), then returns to the page it was written on. */
export async function messageUser(formData: FormData) {
  await requireAdmin();
  const userId = String(formData.get("user_id"));
  const conversationId = formData.get("conversation_id");
  const back = conversationId ? `/admin/conversations/${encodeURIComponent(String(conversationId))}` : `/admin/users/${encodeURIComponent(userId)}`;
  const text = parseTeamMessage(formData.get("message"));
  if (!text) redirect(`${back}?sent=invalid#message`);
  const db = createAdminSupabase();
  const apns = new ApnsClient();
  let reached: Awaited<ReturnType<typeof sendTeamMessage>>;
  try {
    reached = await sendTeamMessage(db, userId, text, (p) => pushToUserDevices(db, apns, userId, p));
  } finally {
    apns.close();
  }
  redirect(`${back}?sent=${reached ?? "failed"}#message`);
}
