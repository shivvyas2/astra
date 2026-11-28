import Link from "next/link";
import { getI18n } from "@/lib/i18n/server";
import { nakshatra } from "@/lib/i18n/astro";
import { CITIES, type City } from "@/lib/tools/cities";
import { toolPath, type ToolLocale } from "@/lib/tools/paths";
import type { PanchangData } from "@/lib/tools/panchang";

export const cityName = (c: Pick<City, "name" | "hi" | "gu">, locale: string) => (locale === "hi" ? c.hi : locale === "gu" ? c.gu : c.name);

/** Today, for one city: the five limbs, the hours to use and the hours to leave. */
export async function PanchangView({ data, city, locale, cityLabel }: { data: PanchangData; city: City | null; locale: ToolLocale; cityLabel: string }) {
  const i18n = await getI18n();
  const { t, f } = i18n;
  const p = t.tools.panchang;
  const n = t.tools.names;
  const date = i18n.date(`${data.date}T12:00:00Z`, { weekday: "long", day: "numeric", month: "long", year: "numeric", timeZone: "UTC" });
  const tithi = data.tithi.index === 15 ? n.tithi[14] : data.tithi.index === 30 ? n.tithi[15] : `${data.tithi.index < 15 ? n.paksha.shukla : n.paksha.krishna} ${n.tithi[(data.tithi.index - 1) % 15]}`;
  const until = (x: { until: string; nextDay: boolean }) => f(p.until, { time: x.nextDay ? `${x.until} (+1)` : x.until });
  const month = n.months[data.month.month];
  const rows: [string, string, string?][] = [
    [p.sunrise, data.sunrise],
    [p.sunset, data.sunset],
    [p.tithi, tithi, until(data.tithi)],
    [p.nakshatra, nakshatra(i18n, data.nakshatra.name), until(data.nakshatra)],
    [p.yoga, n.yoga[data.yoga.index], until(data.yoga)],
    [p.lunarMonth, data.month.extra ? f(n.adhika, { month }) : month],
    [p.rahuKaal, `${data.rahuKaal.from} – ${data.rahuKaal.to}`],
    [p.abhijit, data.abhijit ? `${data.abhijit.from} – ${data.abhijit.to}` : p.noAbhijit],
    ...(data.bhadra.length ? [[p.bhadra, data.bhadra.map((b) => `${b.from} – ${b.to}`).join(", ")] as [string, string]] : []),
  ];
  const base = toolPath("panchang", locale);
  return (
    <>
      <p className="mt-3 text-muted">{f(p.blurb, { city: cityLabel, date })}</p>
      <dl className="brut-card mt-6 grid gap-x-6 p-5 sm:grid-cols-2">
        {rows.map(([label, value, note]) => (
          <div key={label} className="border-b border-rule py-3">
            <dt className="eyebrow">{label}</dt>
            <dd className="mt-1 text-lg">
              {value}
              {note && <span className="ml-2 text-sm text-muted">{note}</span>}
            </dd>
          </div>
        ))}
      </dl>
      <h2 className="eyebrow mt-8">{p.choghadiya}</h2>
      <ol className="mt-2 grid gap-2 sm:grid-cols-2">
        {data.choghadiya.map((c) => (
          <li key={c.from} className={`flex items-center justify-between rounded-[14px] border px-4 py-3 text-sm ${c.good ? "border-accent/60" : "border-line text-muted"}`}>
            <span className={c.good ? "font-medium" : ""}>{n.choghadiya[c.name as keyof typeof n.choghadiya] ?? c.name}</span>
            <span className="tabular-nums">{c.from} – {c.to}</span>
            <span className={`text-xs ${c.good ? "text-accent" : ""}`}>{c.good ? p.good : p.avoid}</span>
          </li>
        ))}
      </ol>
      <h2 className="eyebrow mt-8">{p.other}</h2>
      <nav aria-label={p.other} className="mt-2 flex flex-wrap gap-2">
        {CITIES.map((c) => (
          <Link key={c.slug} href={`${base}?city=${c.slug}`} aria-current={c.slug === city?.slug ? "page" : undefined} className={`brut-chip${c.slug === city?.slug ? " is-active" : ""}`}>
            {cityName(c, locale)}
          </Link>
        ))}
      </nav>
    </>
  );
}
