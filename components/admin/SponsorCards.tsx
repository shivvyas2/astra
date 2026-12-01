import { AreaChart } from "@/components/admin/AreaChart";
import { Bars, Stat } from "@/components/admin/Figures";
import { fmtInt, fmtPct } from "@/lib/admin/format";
import { SPONSOR } from "@/lib/sponsor/brand";
import type { SponsorStats } from "@/lib/admin/types";

const PLACE: Record<string, string> = { today: "Today (web)", today_ios: "Today (iPhone)", home: "Home (web)", ask: "Ask (web)", ask_ios: "Ask (iPhone)", kundli_ios: "Kundli (iPhone)", tool: "Free tools", profile: "Profile" };
const PRODUCT: Record<string, string> = { ...Object.fromEntries(SPONSOR.products.map((p) => [p.id, p.name])), site: "Brand site", credit: "Thank-you line" };

/**
 * One ad, or all of them: who saw it, who tapped, and whether it bothers
 * anyone. `names` are the cards sent from the dashboard, by "c:<id>".
 */
export function SponsorCards({ s, title, names = {}, children }: { s: SponsorStats; title: string; names?: Record<string, string>; children?: React.ReactNode }) {
  const asked = s.feedback.useful + s.feedback.fine + s.feedback.annoying;
  const rows = (list: SponsorStats["byPlacement"], labels: Record<string, string>) =>
    list.map((r) => ({ label: labels[r.key] ?? (r.key.startsWith("c:") ? "A sent card" : r.key), value: r.clicks, display: fmtInt(r.clicks), note: `of ${fmtInt(r.views)} views` }));
  const sent = s.ad.startsWith("c:");
  return (
    <section className="adm-card mb-4" aria-labelledby="sponsor">
      <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
        <h2 id="sponsor" className="adm-card-title">{title}, {s.days} days</h2>
        {children}
      </div>
      <div className="adm-strip" style={{ "--cols": 5 } as React.CSSProperties}>
        <Stat label="Views" value={fmtInt(s.views)} unit={`${fmtInt(s.viewers)} people`} />
        <Stat label="Taps" value={fmtInt(s.clicks)} unit={`${fmtInt(s.clickers)} people`} />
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
          <h3 className="adm-label mb-3 mt-5">Who sees it</h3>
          <Bars rows={rows(s.byCountry, {})} empty="No views yet." />
        </div>
        <div>
          {!sent && (
            <>
              <h3 className="adm-label mb-3">What they tapped</h3>
              <Bars rows={rows(s.byProduct, { ...PRODUCT, ...names })} empty="No taps yet." />
            </>
          )}
          <h3 className={`adm-label mb-3 ${sent ? "" : "mt-5"}`}>What people said</h3>
          <Bars
            rows={[
              { label: "Useful", value: s.feedback.useful, display: fmtInt(s.feedback.useful) },
              { label: "Don't mind it", value: s.feedback.fine, display: fmtInt(s.feedback.fine) },
              { label: "Annoying", value: s.feedback.annoying, display: fmtInt(s.feedback.annoying) },
            ]}
            empty="Nobody has answered yet."
          />
        </div>
      </div>
      <p className="adm-label mt-4">
        {s.ad === "all" ? "" : "A hide or an answer counts for the ad that person had last seen. "}
        Sales are counted by the sponsor, not here.
      </p>
    </section>
  );
}
