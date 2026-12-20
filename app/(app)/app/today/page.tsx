import { Fragment } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import { requireBirthProfile } from "@/lib/data/requireProfile";
import { createServerSupabase } from "@/lib/supabase/server";
import { ScreenHeader } from "@/components/ScreenHeader";
import { WebPushControls } from "@/components/WebPushControls";
import { SponsorCard } from "@/components/SponsorCard";
import { getI18n, getRegion } from "@/lib/i18n/server";
import { displayZone } from "@/lib/i18n/region";
import type { I18n } from "@/lib/i18n/core";

export const dynamic = "force-dynamic";

type Reading = { id: string; for_date: string; slot: "morning" | "night"; title: string; body: string; detail: string };
type Alert = { id: string; severity: "info" | "caution" | "warning"; kinds: string[]; title: string; body: string; detail: string; created_at: string };

/** A reading's `for_date`: a calendar day, written in UTC so no zone moves it. */
function day(i: I18n, iso: string): string {
  return i.date(`${iso.slice(0, 10)}T12:00:00Z`, { weekday: "long", month: "long", day: "numeric", timeZone: "UTC" });
}

/**
 * Today on the web: the morning and evening readings and the alerts the
 * hourly job writes, newest first, the same rows the iPhone's Today tab
 * shows. Also where this browser turns notifications on.
 */
export default async function TodayPage() {
  await requireBirthProfile();
  const db = await createServerSupabase();
  const [i18n, { zone: requestZone }] = await Promise.all([getI18n(), getRegion()]);
  const { t, f } = i18n;
  const [{ data: readings }, { data: alerts }, { data: profile }] = await Promise.all([
    db.from("daily_readings").select("id, for_date, slot, title, body, detail").order("for_date", { ascending: false }).order("slot", { ascending: true }).limit(14),
    db.from("alerts").select("id, severity, kinds, title, body, detail, created_at").order("created_at", { ascending: false }).limit(20),
    db.from("birth_profiles").select("timezone").maybeSingle(),
  ]);
  // An alert's created_at is a moment: shown on the day it was where the
  // reader is now, else where they were born, else UTC; never the server's.
  const zone = displayZone(requestZone, (profile as { timezone?: string | null } | null)?.timezone);

  return (
    <div className="h-full overflow-y-auto">
      <div className="mx-auto max-w-2xl px-4 py-10 sm:px-6">
        <ScreenHeader eyebrow={t.today.eyebrow} title={t.today.title} blurb={t.today.blurb} />

        <div className="mt-8">
          <WebPushControls publicKey={process.env.NEXT_PUBLIC_VAPID_PUBLIC_KEY ?? null} />
        </div>

        <section className="mt-10">
          <h2 className="eyebrow">{t.today.readings}</h2>
          {(readings as Reading[] | null)?.length ? (
            (readings as Reading[]).map((r, i) => (
              <Fragment key={r.id}>
              <details className="group border-b border-rule py-4">
                <summary className="flex cursor-pointer list-none items-start justify-between gap-4 [&::-webkit-details-marker]:hidden">
                  <span>
                    <span className="block text-sm text-muted">
                      {f(t.today.when, { day: day(i18n, r.for_date), slot: r.slot === "morning" ? t.today.morning : t.today.evening })}
                    </span>
                    <span className="mt-1 block text-[17px] font-semibold">{r.title}</span>
                    <span className="mt-1 block text-[15px] text-muted">{r.body}</span>
                  </span>
                  <span aria-hidden className="mt-1 text-muted transition-transform group-open:rotate-45">+</span>
                </summary>
                <div className="prose-reading mt-3 max-w-none text-[15px]">
                  <ReactMarkdown remarkPlugins={[remarkGfm]}>{r.detail}</ReactMarkdown>
                </div>
              </details>
              {/* After the person's own reading, never before it. */}
              {i === 0 && <SponsorCard placement="today" className="py-4" />}
              </Fragment>
            ))
          ) : (
            <>
              <p className="mt-3 text-[15px] text-muted">{t.today.noReadings}</p>
              <SponsorCard placement="today" className="mt-6" />
            </>
          )}
        </section>

        <section className="mt-10">
          <h2 className="eyebrow">{t.today.alerts}</h2>
          {(alerts as Alert[] | null)?.length ? (
            (alerts as Alert[]).map((a) => (
              <details key={a.id} className="group border-b border-rule py-4">
                <summary className="flex cursor-pointer list-none items-start justify-between gap-4 [&::-webkit-details-marker]:hidden">
                  <span>
                    <span className={`block text-sm ${a.severity === "warning" ? "text-ember" : "text-muted"}`}>
                      {t.today.severity[a.severity]}, {i18n.date(a.created_at, { month: "long", day: "numeric", timeZone: zone })}
                    </span>
                    <span className="mt-1 block text-[17px] font-semibold">{a.title}</span>
                    <span className="mt-1 block text-[15px] text-muted">{a.body}</span>
                  </span>
                  <span aria-hidden className="mt-1 text-muted transition-transform group-open:rotate-45">+</span>
                </summary>
                <div className="prose-reading mt-3 max-w-none text-[15px]">
                  <ReactMarkdown remarkPlugins={[remarkGfm]}>{a.detail}</ReactMarkdown>
                </div>
              </details>
            ))
          ) : (
            <p className="mt-3 text-[15px] text-muted">{t.today.noAlerts}</p>
          )}
        </section>
      </div>
    </div>
  );
}
