"use client";
import { useMemo, useState } from "react";
import { saveCopy } from "@/app/admin/sponsor/actions";
import { LOCALE_LABEL, LOCALES, type Locale } from "@/lib/i18n/config";
import { COPY_FIELDS, PLANETS, type Copy, type Planet } from "@/lib/sponsor/copy";
import { DAY_PRODUCT, SPONSOR } from "@/lib/sponsor/brand";

const fill = (template: string, values: Record<string, string>) => template.replace(/\{(\w+)\}/g, (match, key: string) => values[key] ?? match);
const WEEKDAY_OF: Record<Planet, number> = { Moon: 1, Mars: 2, Mercury: 3, Jupiter: 4, Venus: 5, Saturn: 6, Sun: 7 };

/** The daily card as people will see it in the app (dark), with the wording being typed. */
function Preview({ line, planet, abroad }: { line: (key: string) => string; planet: Planet; abroad: boolean }) {
  const day = DAY_PRODUCT[WEEKDAY_OF[planet]];
  const product = SPONSOR.products.find((p) => p.id === day.product) ?? SPONSOR.products[0];
  return (
    <div style={{ background: "#0d0d0d", color: "#f4f1ea", borderRadius: 22, overflow: "hidden", display: "flex", border: "1px solid #333" }}>
      <div style={{ background: "#f6f1e8", width: 128, flex: "none", display: "flex", alignItems: "center", justifyContent: "center", padding: 8 }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={product.image} alt="" style={{ maxHeight: 120, maxWidth: "100%", objectFit: "contain" }} />
      </div>
      <div style={{ padding: 16, minWidth: 0 }}>
        <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center", fontSize: 11, color: "#a3a09a" }}>
          <span style={{ border: "1px solid #444", borderRadius: 999, padding: "1px 8px", textTransform: "uppercase", letterSpacing: "0.08em" }}>Sponsored</span>
          {line("colourTitle")} · {SPONSOR.name}
        </div>
        <p style={{ marginTop: 8, fontSize: 15 }}>{line(`day.${planet}`)}</p>
        <p style={{ marginTop: 4, fontSize: 13, color: "#a3a09a" }}>{fill(line("product"), { name: product.name, roast: product.roast.toLowerCase() })}</p>
        <p style={{ marginTop: 4, fontSize: 12, color: "#a3a09a" }}>{fill(line(abroad ? "offerAbroad" : "offer"), { price: product.price, code: SPONSOR.code })}</p>
        <span style={{ display: "inline-block", marginTop: 12, background: "#f4f1ea", color: "#111", borderRadius: 999, padding: "10px 16px", fontSize: 14 }}>{fill(line("shop"), { name: product.name })} →</span>
      </div>
    </div>
  );
}

/**
 * The daily card's wording, one language at a time. A filled line replaces
 * the built-in words (shown greyed in each box); an empty one uses them.
 */
export function SponsorCopyEditor({ copy, defaults, ready, startLocale }: { copy: Record<Locale, Copy>; defaults: Record<Locale, Copy>; ready: boolean; startLocale?: string }) {
  const [locale, setLocale] = useState<Locale>((LOCALES as readonly string[]).includes(startLocale ?? "") ? (startLocale as Locale) : "en");
  const [values, setValues] = useState<Record<Locale, Copy>>(copy);
  const [planet, setPlanet] = useState<Planet>("Moon");
  const [abroad, setAbroad] = useState(false);
  const mine = values[locale];
  const line = useMemo(() => (key: string) => mine[key]?.trim() || defaults[locale][key] || "", [mine, defaults, locale]);
  const changed = COPY_FIELDS.filter((f) => (mine[f.key] ?? "").trim()).length;
  const set = (key: string, value: string) => setValues({ ...values, [locale]: { ...mine, [key]: value } });

  return (
    <section className="adm-card mb-4" aria-labelledby="sponsor-wording">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="sponsor-wording" className="adm-card-title">Daily card wording</h2>
        <div role="tablist" aria-label="Language" className="flex gap-1">
          {LOCALES.map((l) => (
            <button key={l} type="button" role="tab" aria-selected={l === locale} onClick={() => setLocale(l)} className="adm-pill adm-pill--sm">
              {LOCALE_LABEL[l]}
            </button>
          ))}
        </div>
      </div>
      <p className="adm-muted mt-1 text-sm">
        The words on the sock card people see each day. Type over a line to change it; leave it empty to use the built-in words shown in grey.
        Changes reach the website and the iPhone app within a minute, with no app update.
      </p>
      {!ready && <p className="adm-note mt-3">Run migration 0024 (sponsor_copy) first. Until then the card uses its built-in words and nothing here is saved.</p>}

      <div className="mt-4 grid gap-6 lg:grid-cols-2">
        <form action={saveCopy} className="space-y-3" key={locale}>
          <input type="hidden" name="locale" value={locale} />
          {COPY_FIELDS.map((f) => {
            const props = { name: f.key, maxLength: f.max, className: "adm-input mt-1 w-full", value: mine[f.key] ?? "", placeholder: defaults[locale][f.key], onChange: (e: { target: { value: string } }) => set(f.key, e.target.value) };
            return (
              <label key={f.key} className="block">
                <span className="adm-label">{f.label}</span>
                {f.long ? <textarea rows={2} {...props} /> : <input {...props} />}
                <span className="adm-muted mt-1 block text-xs">
                  {f.hint}
                  {f.uses.length > 0 && <> The app fills in {f.uses.map((u) => `{${u}}`).join(" and ")}.</>}
                </span>
              </label>
            );
          })}
          <div className="flex flex-wrap items-center gap-3 pt-1">
            <button type="submit" className="adm-pill adm-pill--dark" disabled={!ready}>Save {LOCALE_LABEL[locale]} wording</button>
            <span className="adm-muted text-xs">{changed === 0 ? "All built-in words." : `${changed} of ${COPY_FIELDS.length} lines changed.`}</span>
          </div>
        </form>

        <div>
          <span className="adm-label">Preview</span>
          <div className="mt-1"><Preview line={line} planet={planet} abroad={abroad} /></div>
          <div className="mt-3 flex flex-wrap gap-1" role="group" aria-label="Day to preview">
            {PLANETS.map((p) => (
              <button key={p} type="button" aria-pressed={p === planet} onClick={() => setPlanet(p)} className={`adm-pill adm-pill--sm ${p === planet ? "adm-pill--on" : "adm-pill--ghost"}`}>
                {p}
              </button>
            ))}
          </div>
          <label className="adm-muted mt-3 flex items-center gap-2 text-xs">
            <input type="checkbox" checked={abroad} onChange={(e) => setAbroad(e.target.checked)} />
            Show it as someone outside the US sees it
          </label>
          <p className="adm-muted mt-3 text-xs">
            Each language is saved on its own. A card sent from “New card” below replaces this one while it is live, and keeps the words typed there.
          </p>
        </div>
      </div>
    </section>
  );
}
