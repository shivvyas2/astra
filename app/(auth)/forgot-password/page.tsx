import Link from "next/link";
import { Notice } from "@/components/Notice";
import { getI18n } from "@/lib/i18n/server";
import { authErrorMessage } from "@/lib/i18n/errors";
import { sendResetCode } from "../actions";

/** Forgot password: an email, then the code screen, then /new-password. */
export default async function ForgotPasswordPage({ searchParams }: { searchParams: Promise<{ error?: string }> }) {
  const { error } = await searchParams;
  const i18n = await getI18n();
  const { t } = i18n;
  return (
    <div className="w-full max-w-sm">
      <h1 className="headline text-4xl sm:text-5xl">{t.auth.forgotTitle}</h1>
      <p className="mt-3 text-[15px] leading-relaxed text-muted">{t.auth.forgotSubtitle}</p>
      {error && <Notice className="mt-5">{authErrorMessage(i18n, error)}</Notice>}
      <form action={sendResetCode} className="mt-8 space-y-5">
        <div aria-hidden className="pointer-events-none absolute -left-[9999px] h-px w-px overflow-hidden">
          <input name="website" type="text" tabIndex={-1} autoComplete="off" defaultValue="" />
        </div>
        <label className="block">
          <span className="eyebrow block">{t.auth.email}</span>
          <input name="email" type="email" autoComplete="email" required placeholder={t.auth.emailPlaceholder} className="brut-field" />
        </label>
        <button className="brut-btn brut-btn-primary min-h-[54px] w-full">{t.auth.sendCode}</button>
      </form>
      <Link href="/login" className="mt-4 inline-flex min-h-[44px] items-center text-sm text-muted underline underline-offset-4 hover:text-fg">
        {t.auth.backToSignIn}
      </Link>
    </div>
  );
}
