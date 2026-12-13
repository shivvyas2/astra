import Link from "next/link";
import { headers } from "next/headers";
import { Notice } from "@/components/Notice";
import { PHONE_COUNTRIES } from "@/lib/auth/phone";
import { PRIVACY_PATH, TERMS_PATH } from "@/lib/billing/copy";
import { getI18n } from "@/lib/i18n/server";
import { rich } from "@/lib/i18n/rich";

export async function AuthForm({
  title,
  subtitle,
  primaryLabel,
  primaryAction,
  codeAction,
  phoneAction,
  from,
  method = "email",
  footer,
  error,
}: {
  title: string;
  subtitle?: string;
  primaryLabel: string;
  primaryAction: (fd: FormData) => void;
  /** Emails a six-digit code in place of a password. */
  codeAction?: (fd: FormData) => void;
  /** Sends a texted code; with it, an Email | Phone switch appears. */
  phoneAction?: (fd: FormData) => void;
  /** Which page this is, so the method switch and errors come back here. */
  from?: "login" | "signup";
  method?: "email" | "phone";
  footer: React.ReactNode;
  error?: string;
}) {
  const { t } = await getI18n();
  // US visitors start on +1; everyone else on +91, where most readers are.
  const country = (await headers()).get("x-vercel-ip-country") === "US" ? "US" : "IN";
  const phone = phoneAction && method === "phone";
  const path = from === "signup" ? "/signup" : "/login";
  const link = (href: string) => (s: string) => (
    <Link href={href} className="underline underline-offset-2 hover:text-fg">{s}</Link>
  );
  const small = "inline-flex min-h-[44px] items-center text-sm text-muted underline underline-offset-4 hover:text-fg";
  return (
    <div className="w-full max-w-sm">
      <h1 className="headline text-4xl sm:text-5xl">{title}</h1>
      {(phone ? t.auth.phoneSubtitle : subtitle) && (
        <p className="mt-3 text-[15px] leading-relaxed text-muted">{phone ? t.auth.phoneSubtitle : subtitle}</p>
      )}
      {error && <Notice className="mt-5">{error}</Notice>}
      {phone ? (
        <form className="mt-8 space-y-5">
          <input type="hidden" name="from" value={from ?? "login"} />
          <Honeypot />
          <label className="block">
            <span className="eyebrow block">{t.auth.phone}</span>
            <span className="phone-row">
              <select name="country" defaultValue={country} aria-label={t.auth.country} className="brut-field w-[5.75rem] shrink-0 pr-1">
                {PHONE_COUNTRIES.map((c) => (
                  <option key={c.code} value={c.code}>
                    {c.flag} {c.dial}
                  </option>
                ))}
              </select>
              <span className="h-5 w-px bg-line" aria-hidden />
              <input
                name="phone"
                type="tel"
                inputMode="tel"
                autoComplete="tel-national"
                required
                placeholder={t.auth.phonePlaceholder}
                className="brut-field"
              />
            </span>
          </label>
          <button formAction={phoneAction} className="brut-btn brut-btn-primary min-h-[54px] w-full">
            {t.auth.textMeCode}
          </button>
          {/* Plain links, so the switch works without JavaScript. */}
          <Link href={path} className={small}>{t.auth.useEmail}</Link>
        </form>
      ) : (
        <form className="mt-8 space-y-5">
          <input type="hidden" name="from" value={from ?? "login"} />
          <Honeypot />
          <label className="block">
            <span className="eyebrow block">{t.auth.email}</span>
            <input name="email" type="email" autoComplete="email" required placeholder={t.auth.emailPlaceholder} className="brut-field" />
          </label>
          <label className="block">
            <span className="eyebrow block">{t.auth.password}</span>
            <input
              name="password"
              type="password"
              autoComplete={from === "signup" ? "new-password" : "current-password"}
              placeholder={t.auth.passwordPlaceholder}
              className="brut-field"
            />
          </label>
          <button formAction={primaryAction} className="brut-btn brut-btn-primary min-h-[54px] w-full">{primaryLabel}</button>
          <div className="-mt-1 flex flex-wrap items-center justify-between gap-x-4">
            <Link href="/forgot-password" className={small}>{t.auth.forgotPassword}</Link>
            {codeAction && (
              <button formAction={codeAction} className={small}>{t.auth.emailMeCode}</button>
            )}
            {phoneAction && <Link href={`${path}?method=phone`} className={small}>{t.auth.usePhone}</Link>}
          </div>
        </form>
      )}
      <div className="mt-8 text-xs leading-relaxed text-muted">
        <p>{rich(t.auth.agree, { terms: link(TERMS_PATH), privacy: link(PRIVACY_PATH) })}</p>
        <p className="mt-1">{footer}</p>
      </div>
    </div>
  );
}

/** Hidden from people and from screen readers; only a script fills it in. */
function Honeypot() {
  return (
    <div aria-hidden className="pointer-events-none absolute -left-[9999px] h-px w-px overflow-hidden">
      <label>
        Website
        <input name="website" type="text" tabIndex={-1} autoComplete="off" defaultValue="" />
      </label>
    </div>
  );
}
