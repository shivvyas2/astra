"use client";
import { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { SponsorCards } from "@/components/admin/SponsorCards";
import { LIMITS, STAT_RANGES } from "@/lib/sponsor/campaign";
import { SPONSOR } from "@/lib/sponsor/brand";
import type { SponsorStats } from "@/lib/admin/types";
import { AdminShell } from "@/components/AdminShell";
import { deleteCampaign, goLive, saveCampaign, stopCampaign } from "@/app/admin/sponsor/actions";
import { fmtInt } from "@/lib/admin/format";
import type { CampaignRow } from "@/lib/sponsor/campaigns";
import { SponsorCopyEditor } from "@/components/admin/SponsorCopyEditor";
import type { Copy } from "@/lib/sponsor/copy";
import type { Locale } from "@/lib/i18n/config";

const FIELDS = { brand: "BeanSocks", headline: "", body: "", button: "Shop", link: "https://shop.beansocks.co/discount/NEW10?redirect=/", image: "" };

/** The card as people will see it in the app (dark), before it goes out. */
function Preview({ v }: { v: typeof FIELDS }) {
  return (
    <div style={{ background: "#0d0d0d", color: "#f4f1ea", borderRadius: 22, overflow: "hidden", display: "flex", border: "1px solid #333" }}>
      <div style={{ background: "#f6f1e8", width: 128, flex: "none", display: "flex", alignItems: "center", justifyContent: "center", padding: 8 }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        {v.image ? <img src={v.image} alt="" style={{ maxHeight: 120, maxWidth: "100%", objectFit: "contain" }} /> : <span style={{ color: "#9a958c", fontSize: 12 }}>Image</span>}
      </div>
      <div style={{ padding: 16, minWidth: 0, flex: 1 }}>
        <div style={{ display: "flex", gap: 8, alignItems: "center", fontSize: 11, color: "#a3a09a" }}>
          <span style={{ border: "1px solid #444", borderRadius: 999, padding: "1px 8px", textTransform: "uppercase", letterSpacing: "0.08em" }}>Sponsored</span>
          <span style={{ flex: 1 }}>{v.brand}</span>
          <span aria-hidden style={{ fontSize: 16 }}>⋯</span>
        </div>
        <p style={{ marginTop: 8, fontSize: 15 }}>{v.headline || "Headline"}</p>
        {v.body && <p style={{ marginTop: 4, fontSize: 13, color: "#a3a09a" }}>{v.body}</p>}
        <span style={{ display: "inline-block", marginTop: 12, background: "#f4f1ea", color: "#111", borderRadius: 999, padding: "10px 16px", fontSize: 14 }}>{v.button || "Button"} →</span>
      </div>
    </div>
  );
}

export function SponsorAdminView({ rows, ready, status, stats, copy, copyReady, defaults }: { rows: CampaignRow[]; ready: boolean; status: Record<string, string | undefined>; stats: SponsorStats; copy: Record<Locale, Copy>; copyReady: boolean; defaults: Record<Locale, Copy> }) {
  const [v, setV] = useState(FIELDS);
  const router = useRouter();
  const at = (ad: string, days: number) => `/admin/sponsor?ad=${encodeURIComponent(ad)}&days=${days}`;
  const names: Record<string, string> = Object.fromEntries(rows.map((r) => [`c:${r.id}`, r.headline]));
  const title = stats.ad === "all" ? "All ads" : stats.ad === "daily" ? `Daily ${SPONSOR.name} card` : `“${names[stats.ad]}”`;
  const live = rows.find((r) => r.live && (!r.ends_at || Date.parse(r.ends_at) > Date.now()));
  const field = (k: keyof typeof FIELDS, label: string, hint: string, max: number, long = false) => (
    <label className="block">
      <span className="adm-label">{label}</span>
      {long ? (
        <textarea name={k} maxLength={max} rows={2} className="adm-input mt-1 w-full" value={v[k]} onChange={(e) => setV({ ...v, [k]: e.target.value })} placeholder={hint} />
      ) : (
        <input name={k} maxLength={max} className="adm-input mt-1 w-full" value={v[k]} onChange={(e) => setV({ ...v, [k]: e.target.value })} placeholder={hint} />
      )}
    </label>
  );
  const note = status.error ?? (status.saved ? "Saved as a draft. Press Go live to send it to everyone." : status.live ? "Live. Everyone sees it now, on the website and the iPhone app." : status.stopped ? "Stopped. People see the daily BeanSocks card again." : status.deleted ? "Deleted." : status.copy ? "Wording saved. The website and the iPhone app show it within a minute." : null);

  return (
    <AdminShell title="Sponsor">
      {note && <p className="adm-note mb-4" role="status">{note}</p>}
      {!ready && <p className="adm-note mb-4">Run migration 0023 (sponsor_campaigns) first.</p>}

      <SponsorCards s={stats} title={title} names={names}>
        <div className="flex flex-wrap items-center gap-2">
          <label>
            <span className="sr-only">Ad</span>
            <select className="adm-input" value={stats.ad} onChange={(e) => router.push(at(e.target.value, stats.days))}>
              <option value="all">All ads</option>
              <option value="daily">Daily {SPONSOR.name} card</option>
              {rows.map((r) => (
                <option key={r.id} value={`c:${r.id}`}>{r.headline}</option>
              ))}
            </select>
          </label>
          {STAT_RANGES.map((d) => (
            <Link key={d} href={at(stats.ad, d)} className="adm-pill adm-pill--sm" aria-current={d === stats.days ? "page" : undefined}>
              {d} days
            </Link>
          ))}
        </div>
      </SponsorCards>

      <section className="adm-card mb-4">
        <h2 className="adm-card-title">Now showing</h2>
        <p className="adm-muted mt-1 text-sm">
          {live ? <>“{live.headline}” from {live.brand}, to {live.audience === "us" ? "people in the US" : "everyone"}{live.ends_at ? `, until ${live.ends_at.slice(0, 10)}` : ""}.</> : "The daily BeanSocks sock card (a different pair each day)."}
        </p>
        <p className="adm-muted mt-1 text-xs">It appears on Today, Ask and Kundli in the app, and on the website’s home, Ask, Today and free tool pages. Hide-for-a-week, “annoying” and the one-time question still apply.</p>
      </section>

      <SponsorCopyEditor copy={copy} defaults={defaults} ready={copyReady} startLocale={status.lang} />

      <section className="adm-card mb-4">
        <h2 className="adm-card-title">New card</h2>
        <div className="mt-4 grid gap-6 lg:grid-cols-2">
          <form action={saveCampaign} className="space-y-3">
            {field("brand", "Brand", "BeanSocks", 40)}
            {field("headline", "Headline", "New colour: The Milk, in ivory", LIMITS.headline)}
            {field("body", "One detail (optional)", "10% off this week", LIMITS.body)}
            {field("button", "Button", "Shop", LIMITS.button)}
            {field("link", "Link (https://)", "https://shop.beansocks.co/products/…", 500)}
            {field("image", "Image link (https://, a product photo on a plain background)", "https://beansocksco.vercel.app/img/cutouts/milk.webp", 500)}
            <div className="grid grid-cols-2 gap-3">
              <label className="block">
                <span className="adm-label">Who sees it</span>
                <select name="audience" className="adm-input mt-1 w-full" defaultValue="everyone">
                  <option value="everyone">Everyone</option>
                  <option value="us">People in the US only</option>
                </select>
              </label>
              <label className="block">
                <span className="adm-label">Ends after (optional)</span>
                <input type="date" name="ends" className="adm-input mt-1 w-full" />
              </label>
            </div>
            <button type="submit" className="adm-pill adm-pill--dark">Save draft</button>
          </form>
          <div>
            <span className="adm-label">Preview</span>
            <div className="mt-1"><Preview v={v} /></div>
            <p className="adm-muted mt-2 text-xs">Text appears as you type it, in every language. The link opens as is, so add any UTM or discount code to it.</p>
          </div>
        </div>
      </section>

      <section className="adm-card">
        <h2 className="adm-card-title">Cards</h2>
        {rows.length === 0 ? (
          <p className="adm-muted mt-2 text-sm">None yet.</p>
        ) : (
          <div className="mt-3 overflow-x-auto">
            <table className="adm-table">
              <thead>
                <tr><th className="text-left">Card</th><th>Who</th><th>Seen by</th><th>Taps</th><th>Tap rate</th><th /></tr>
              </thead>
              <tbody>
                {rows.map((r) => {
                  const on = r === live;
                  return (
                    <tr key={r.id}>
                      <td className="py-2">
                        <div className="flex items-center gap-2">{on && <span className="adm-chip adm-chip--lime">Live</span>}<span>{r.headline}</span></div>
                        <div className="adm-label">{r.brand} · {r.created_at.slice(0, 10)}{r.ends_at ? ` → ${r.ends_at.slice(0, 10)}` : ""}</div>
                      </td>
                      <td className="text-center">{r.audience === "us" ? "US" : "All"}</td>
                      <td className="text-center">{fmtInt(r.viewers)}</td>
                      <td className="text-center">{fmtInt(r.taps)}</td>
                      <td className="text-center">{r.viewers ? `${((r.taps / r.viewers) * 100).toFixed(1)}%` : "–"}</td>
                      <td className="text-right whitespace-nowrap">
                        <Link href={at(`c:${r.id}`, stats.days)} className="adm-pill adm-pill--sm adm-pill--ghost mr-2">Stats</Link>
                        <form action={on ? stopCampaign : goLive} className="inline">
                          <input type="hidden" name="id" value={r.id} />
                          <button type="submit" className={`adm-pill adm-pill--sm ${on ? "adm-pill--ghost" : "adm-pill--dark"}`}>{on ? "Stop" : "Go live"}</button>
                        </form>
                        {!on && (
                          <form action={deleteCampaign} className="ml-2 inline">
                            <input type="hidden" name="id" value={r.id} />
                            <button type="submit" className="adm-pill adm-pill--sm adm-pill--ghost">Delete</button>
                          </form>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </section>
    </AdminShell>
  );
}
