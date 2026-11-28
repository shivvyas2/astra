"use client";
import { useState } from "react";
import { IntakeForm } from "@/components/IntakeForm";
import { DrawnChart } from "@/components/DrawnChart";
import { planetIn, signIn } from "@/lib/astrology/nameScript";
import { nakshatra as nakshatraName, shortDate } from "@/lib/i18n/astro";
import { useI18n } from "@/lib/i18n/client";
import type { FreeKundli } from "@/lib/tools/compute";

/** The form, then the chart and what it says, on the same page. */
export function KundliTool() {
  const i18n = useI18n();
  const { t, f, names } = i18n;
  const k = t.tools.kundli;
  const [result, setResult] = useState<FreeKundli | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function make(fd: FormData) {
    setBusy(true);
    setError(null);
    const res = await fetch("/api/tools/kundli", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(Object.fromEntries(fd)) }).catch(() => null);
    setBusy(false);
    if (!res?.ok) {
      const code = ((await res?.json().catch(() => null)) as { error?: string } | null)?.error;
      return setError(code === "busy" ? t.tools.errors.busy : code === "details" ? t.tools.errors.details : t.tools.errors.failed);
    }
    setResult((await res.json()) as FreeKundli);
    requestAnimationFrame(() => document.getElementById("result")?.scrollIntoView({ behavior: "smooth" }));
  }

  const date = (iso: string) => shortDate(i18n, iso);
  const rows: [string, string][] = result
    ? [
        [k.lagna, result.lagna ? signIn(names, result.lagna) : "—"],
        [k.moon, signIn(names, result.moonSign)],
        [k.sun, signIn(names, result.sunSign)],
        [k.nakshatra, result.nakshatra ? nakshatraName(i18n, result.nakshatra) : "—"],
        ...(result.dasha
          ? [[k.dasha, f(k.dashaValue, { maha: planetIn(names, result.dasha.mahadasha), antar: planetIn(names, result.dasha.antardasha), until: date(result.dasha.antardashaEnd) })] as [string, string]]
          : []),
        [k.mangal, result.mangal ? k.mangalYes : k.mangalNo],
        [k.sadeSati, result.sadeSati.now ? f(k.sadeSatiNow, { to: date(result.sadeSati.to!) }) : result.sadeSati.from ? f(k.sadeSatiNext, { from: date(result.sadeSati.from), to: date(result.sadeSati.to!) }) : "—"],
      ]
    : [];

  return (
    <>
      <p className="mt-3 max-w-xl text-muted">{k.blurb}</p>
      <div className="brut-card mt-6 p-5 sm:p-6">
        <IntakeForm action={(fd) => void make(fd)} photo={false} lastNameOptional anyAge submitLabel={busy ? "…" : k.submit} />
        {error && <p role="alert" className="mt-3 text-sm text-ember">{error}</p>}
      </div>
      {result && (
        <section id="result" className="mt-8 scroll-mt-6" aria-live="polite">
          <div className="grid gap-6 md:grid-cols-2">
            <DrawnChart block={result.chart} />
            <dl className="divide-y divide-[color:var(--muted)]/30">
              {rows.map(([label, value]) => (
                <div key={label} className="py-3">
                  <dt className="eyebrow">{label}</dt>
                  <dd className="mt-1">{value}</dd>
                </div>
              ))}
            </dl>
          </div>
          {!result.timeKnown && <p className="mt-3 text-sm text-muted">{k.timeUnknown}</p>}
          <h2 className="eyebrow mt-8">{k.planets}</h2>
          <table className="mt-2 w-full text-sm">
            <thead>
              <tr className="text-left text-muted">
                <th className="py-2 font-normal">{k.planet}</th>
                <th className="py-2 font-normal">{k.sign}</th>
                {result.timeKnown && <th className="py-2 text-right font-normal">{k.house}</th>}
              </tr>
            </thead>
            <tbody>
              {result.planets.map((p) => (
                <tr key={p.name} className="border-t border-rule">
                  <td className="py-2">{planetIn(names, p.name)}{p.retrograde ? " ℞" : ""}</td>
                  <td className="py-2">
                    {signIn(names, p.sign)} {Math.floor(p.degree)}°{p.nakshatra ? <span className="text-muted"> · {nakshatraName(i18n, p.nakshatra)}</span> : null}
                  </td>
                  {result.timeKnown && <td className="py-2 text-right tabular-nums">{p.house}</td>}
                </tr>
              ))}
            </tbody>
          </table>
        </section>
      )}
    </>
  );
}
