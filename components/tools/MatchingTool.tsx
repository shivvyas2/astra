"use client";
import { useState } from "react";
import { IntakeForm } from "@/components/IntakeForm";
import { compatSummary, doshaText, kootaCategory, kootaName, kootaNote, verdictText } from "@/lib/i18n/astro";
import { useI18n } from "@/lib/i18n/client";
import type { Compatibility } from "@/lib/compat/compatibility";

const fmt = (n: number) => (Number.isInteger(n) ? String(n) : n.toFixed(1));

/** One person, then the other, then the score: a phone screen holds one form at a time. */
export function MatchingTool() {
  const i18n = useI18n();
  const { t, f } = i18n;
  const m = t.tools.matching;
  const [first, setFirst] = useState<Record<string, unknown> | null>(null);
  const [result, setResult] = useState<Compatibility | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function match(fd: FormData) {
    if (!first) {
      setFirst(Object.fromEntries(fd));
      requestAnimationFrame(() => document.getElementById("second")?.scrollIntoView({ behavior: "smooth" }));
      return;
    }
    setBusy(true);
    setError(null);
    const res = await fetch("/api/tools/matching", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ a: first, b: Object.fromEntries(fd) }) }).catch(() => null);
    setBusy(false);
    if (!res?.ok) {
      const code = ((await res?.json().catch(() => null)) as { error?: string } | null)?.error;
      return setError(code === "busy" ? t.tools.errors.busy : code === "details" ? t.tools.errors.details : t.tools.errors.failed);
    }
    setResult((await res.json()) as Compatibility);
    requestAnimationFrame(() => document.getElementById("result")?.scrollIntoView({ behavior: "smooth" }));
  }

  const a = result?.people.you.name ?? "";
  const b = result?.people.them.name ?? "";
  return (
    <>
      <p className="mt-3 max-w-xl text-muted">{m.blurb}</p>
      <div className="brut-card mt-6 p-5 sm:p-6">
        <p className="eyebrow mb-4">{m.first}</p>
        {first ? (
          <p className="text-sm">
            {String(first.first_name)} · {String(first.birth_date)} · {String(first.place_name)}{" "}
            <button type="button" onClick={() => { setFirst(null); setResult(null); }} className="ml-2 underline underline-offset-2">✎</button>
          </p>
        ) : (
          <IntakeForm action={(fd) => void match(fd)} photo={false} lastNameOptional anyAge submitLabel={m.next} />
        )}
      </div>
      {first && (
        <div id="second" className="brut-card mt-4 scroll-mt-6 p-5 sm:p-6">
          <p className="eyebrow mb-4">{m.second}</p>
          <IntakeForm action={(fd) => void match(fd)} photo={false} lastNameOptional anyAge someoneElse submitLabel={busy ? "…" : m.submit} />
          {error && <p role="alert" className="mt-3 text-sm text-ember">{error}</p>}
        </div>
      )}
      {result && (
        <section id="result" className="mt-8 scroll-mt-6" aria-live="polite">
          <div className="brut-card p-5">
            <p className="eyebrow">{m.score}</p>
            <p className="mt-2 flex items-baseline gap-2">
              <span className="text-7xl font-light tabular-nums tracking-tight text-accent">{fmt(result.guna.total)}</span>
              <span className="text-xl text-muted">/ 36</span>
            </p>
            <p className="mt-1 text-lg font-semibold">{verdictText(i18n, result.guna.total, result.guna.verdict)}</p>
            <p className="mt-3 text-sm text-muted">{compatSummary(i18n, result)}</p>
            <p className="mt-2 text-xs text-muted">{f(m.groomNote, { name: a, total: fmt(result.guna.swappedTotal) })}</p>
          </div>
          <h2 className="eyebrow mt-6">{m.kootas}</h2>
          <ul>
            {result.guna.kootas.map((k) => (
              <li key={k.key} className="flex items-baseline justify-between gap-3 border-b border-rule py-3">
                <span>
                  <span className="block">{kootaName(i18n, k)}</span>
                  <span className="block text-xs text-muted">{kootaNote(i18n, k, result.guna.kootas)}</span>
                </span>
                <span className="shrink-0 text-right">
                  <span className="block font-mono text-sm">{fmt(k.score)} / {k.max}</span>
                  <span className="block font-mono text-[11px] text-muted">{a}: {kootaCategory(i18n, k, k.you)} · {b}: {kootaCategory(i18n, k, k.them)}</span>
                </span>
              </li>
            ))}
          </ul>
          <div className="mt-5 space-y-3">
            {result.guna.doshas.map((d) => {
              const text = doshaText(i18n, d, result.guna.kootas, b);
              return (
                <div key={d.kind} className={`brut-bordered p-3 text-sm ${d.present ? "border-ember/60 bg-ember/10" : ""}`}>
                  <p className="font-semibold">{text.title}</p>
                  <p className="mt-1 text-muted">{text.note}</p>
                </div>
              );
            })}
          </div>
        </section>
      )}
    </>
  );
}
