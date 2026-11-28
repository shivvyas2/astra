import { AreaChart } from "@/components/admin/AreaChart";
import { Bars, Stat } from "@/components/admin/Figures";
import { fmtInt, fmtPct } from "@/lib/admin/format";
import type { SponsorStats } from "@/lib/admin/types";

const PLACE: Record<string, string> = { today: "Today (web)", today_ios: "Today (iPhone)", home: "Home (web)", ask: "Ask (web)", ask_ios: "Ask (iPhone)", kundli_ios: "Kundli (iPhone)", tool: "Free tools", profile: "Profile" };
const PRODUCT: Record<string, string> = { espresso: "The Espresso", latte: "The Latte", milk: "The Milk", fullroast: "The Full Roast", site: "Brand site", credit: "Thank-you line" };

/** The sponsor: who saw it, who went to the shop, and whether it bothers anyone. */
export function SponsorCards({ s }: { s: SponsorStats }) {
  const asked = s.feedback.useful + s.feedback.fine + s.feedback.annoying;
  const rows = (list: SponsorStats["byPlacement"], names: Record<string, string>) =>
    list.map((r) => ({ label: names[r.key] ?? r.key, value: r.clicks, display: fmtInt(r.clicks), note: `of ${fmtInt(r.views)} views` }));
  return (
    <section className="adm-card mb-4" aria-labelledby="sponsor">
      <div className="mb-4 flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="sponsor" className="adm-card-title">BeanSocks, {s.days} days</h2>
        <span className="adm-label">Taps go to the shop with NEW10 applied and utm_source=astrya, so BeanSocks can see sales from Astrya.</span>
      </div>
      <div className="adm-strip" style={{ "--cols": 5 } as React.CSSProperties}>
        <Stat label="Views" value={fmtInt(s.views)} unit={`${fmtInt(s.viewers)} people`} />
        <Stat label="Taps to the shop" value={fmtInt(s.clicks)} unit={`${fmtInt(s.clickers)} people`} />
        <Stat label="Tap rate" value={fmtPct(s.ctr)} />
        <Stat label="Hidden for a week" value={fmtInt(s.hides)} />
        <Stat label="Said annoying" value={fmtInt(s.feedback.annoying)} unit={asked ? `of ${fmtInt(asked)} asked` : "none asked yet"} />
      </div>
      <div className="adm-grid-3 mt-6">
        <div>
          <h3 className="adm-label mb-2">Taps by day</h3>
          <AreaChart label="Taps" points={s.series.map((d) => ({ day: d.day, value: d.clicks }))} height={110} />
        </div>
        <div>
          <h3 className="adm-label mb-3">Where people tap</h3>
          <Bars rows={rows(s.byPlacement, PLACE)} empty="No taps yet." />
          <h3 className="adm-label mb-3 mt-5">Who sees the product</h3>
          <Bars rows={rows(s.byCountry, {})} empty="No views yet." />
        </div>
        <div>
          <h3 className="adm-label mb-3">What they tapped</h3>
          <Bars rows={rows(s.byProduct, PRODUCT)} empty="No taps yet." />
          <h3 className="adm-label mb-3 mt-5">What people said</h3>
          <Bars
            rows={[
              { label: "Useful", value: s.feedback.useful, display: fmtInt(s.feedback.useful) },
              { label: "Don't mind it", value: s.feedback.fine, display: fmtInt(s.feedback.fine) },
              { label: "Annoying", value: s.feedback.annoying, display: fmtInt(s.feedback.annoying) },
            ]}
            empty="Nobody has been asked yet. It asks once, after a tap or after a week of seeing it."
          />
        </div>
      </div>
      <p className="adm-label mt-4">Everyone sees the socks; outside the US the card says they ship to the US only. Location is where people are now, not their birthplace. Sales are counted by BeanSocks in Shopify, not here.</p>
    </section>
  );
}
