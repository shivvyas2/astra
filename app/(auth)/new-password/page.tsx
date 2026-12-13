import { redirect } from "next/navigation";
import { Notice } from "@/components/Notice";
import { getI18n } from "@/lib/i18n/server";
import { authErrorMessage } from "@/lib/i18n/errors";
import { MIN_PASSWORD } from "@/lib/auth/pendingCode";
import { createServerSupabase } from "@/lib/supabase/server";
import { setNewPassword } from "../actions";

export const dynamic = "force-dynamic";

/** Reached signed in: after a reset code, or from Profile's "Change password". */
export default async function NewPasswordPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { data: { user } } = await (await createServerSupabase()).auth.getUser();
  if (!user) redirect("/forgot-password");
  const { error } = await searchParams;
  const i18n = await getI18n();
  const { t } = i18n;
  const field = (name: string, label: string) => (
    <label className="block">
      <span className="eyebrow block">{label}</span>
      <input name={name} type="password" autoComplete="new-password" required minLength={MIN_PASSWORD} className="brut-field" />
    </label>
  );
  return (
    <div className="w-full max-w-sm">
      <h1 className="headline text-4xl sm:text-5xl">{t.auth.newPasswordTitle}</h1>
      <p className="mt-3 text-[15px] leading-relaxed text-muted">{t.auth.newPasswordSubtitle}</p>
      {error && <Notice className="mt-5">{authErrorMessage(i18n, error)}</Notice>}
      <form action={setNewPassword} className="mt-8 space-y-5">
        {/* Lets password managers save the new password against the right account. */}
        <input type="email" name="username" autoComplete="username" defaultValue={user.email ?? ""} readOnly hidden />
        {field("password", t.auth.newPassword)}
        {field("confirm", t.auth.confirmPassword)}
        <button className="brut-btn brut-btn-primary min-h-[54px] w-full">{t.auth.savePassword}</button>
      </form>
    </div>
  );
}
