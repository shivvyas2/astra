"use client";
import { useEffect, useRef, useState } from "react";
import { useI18n } from "@/lib/i18n/client";
import type { Placement, SponsorCard as Card } from "@/lib/sponsor/brand";

type Rating = "useful" | "fine" | "annoying";
/** A card sent from the dashboard arrives as a product card with its words. */
type Wire = Card | { kind: "product"; campaign: true; brand: string; url: string; product: { id: string; image: string } };
type Words = { title?: string; day?: string; product?: string; offer?: string; shop?: string };

/**
 * The sponsor that keeps Astrya free: a product card where they deliver, a
 * thank-you line everywhere else, and once in a while a question in its place.
 * The words come from the server with the card, so wording changed in
 * /admin/sponsor shows here too; the dictionary is only the fallback.
 * Always labelled. Asked for only once it is on screen, so nothing is counted
 * that nobody saw.
 */
export function SponsorCard({ placement, signedIn = true, className = "" }: { placement: Placement; signedIn?: boolean; className?: string }) {
  const { t, f } = useI18n();
  const s = t.sponsor;
  const ref = useRef<HTMLDivElement>(null);
  const [card, setCard] = useState<Wire | null>(null);
  const [words, setWords] = useState<Words | null>(null);
  const [done, setDone] = useState<string | null>(null);
  const [why, setWhy] = useState(false);

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    let asked = false;
    const io = new IntersectionObserver((entries) => {
      if (asked || !entries.some((e) => e.isIntersecting)) return;
      asked = true;
      io.disconnect();
      void fetch(`/api/sponsor?placement=${placement}`)
        .then((r) => (r.ok ? r.json() : null))
        .then((j: { card: Wire | null; text: Words | null } | null) => {
          setCard(j?.card ?? null);
          setWords(j?.text ?? null);
        })
        .catch(() => {});
    });
    io.observe(el);
    return () => io.disconnect();
  }, [placement]);

  async function send(body: { rating?: Rating; hide?: boolean }, message: string) {
    setDone(message);
    await fetch("/api/sponsor/feedback", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify({ placement, ...body }) }).catch(() => {});
  }

  const go = (p: string) => `/go/beansocks?p=${p}&at=${placement}`;
  const tag = <span className="rounded-full border border-line px-2 py-0.5 text-[11px] uppercase tracking-wider text-muted">{s.label}</span>;

  let body: React.ReactNode = null;
  if (done) body = <p className="text-sm text-muted" role="status">{done}</p>;
  else if (card?.kind === "credit") {
    body = (
      <p className="flex flex-wrap items-center gap-2 text-sm text-muted">
        {tag}
        <a href={go("site")} target="_blank" rel="sponsored noopener" className="underline underline-offset-2 hover:text-fg">
          {words?.title ?? f(s.credit, { brand: card.brand })}
        </a>
      </p>
    );
  } else if (card?.kind === "ask") {
    body = (
      <div className="brut-card p-4">
        <div className="flex items-center gap-2">{tag}</div>
        <p className="mt-2 text-[15px]">{f(card.clicked ? s.askClicked : s.askSeen, { brand: card.brand })}</p>
        <div className="mt-3 flex flex-wrap gap-2">
          {(["useful", "fine", "annoying"] as Rating[]).map((r) => (
            <button key={r} type="button" className="brut-chip min-h-[44px]" onClick={() => void send({ rating: r }, r === "annoying" ? s.quiet : s.thanks)}>
              {s[r]}
            </button>
          ))}
        </div>
      </div>
    );
  } else if (card?.kind === "product" && "campaign" in card) {
    body = (
      <div className="brut-card overflow-hidden">
        <div className="flex items-stretch">
          <div className="flex w-32 shrink-0 items-center justify-center bg-[#f6f1e8] p-2 sm:w-40" aria-hidden>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={card.product.image} alt="" className="max-h-32 w-auto object-contain" loading="lazy" />
          </div>
          <div className="min-w-0 flex-1 p-4">
            <div className="flex flex-wrap items-center gap-2">
              {tag}
              <span className="text-xs text-muted">{card.brand}</span>
            </div>
            <p className="mt-2 text-[15px]">{words?.day}</p>
            {words?.product && <p className="mt-1 text-sm text-muted">{words.product}</p>}
            <div className="mt-3 flex flex-wrap items-center gap-x-4 gap-y-2">
              <a href={go(card.product.id)} target="_blank" rel="sponsored noopener" className="brut-btn brut-btn-primary brut-btn-arrow min-h-[44px] px-4 text-sm">
                {words?.shop}
              </a>
              {signedIn && (
                <button type="button" onClick={() => void send({ hide: true }, s.hidden)} className="min-h-[44px] text-xs text-muted underline underline-offset-2 hover:text-fg">
                  {s.hide}
                </button>
              )}
              <button type="button" onClick={() => setWhy((w) => !w)} aria-expanded={why} className="min-h-[44px] text-xs text-muted underline underline-offset-2 hover:text-fg">
                {s.why}
              </button>
            </div>
            {why && <p className="mt-2 text-xs text-muted">{f(s.whyText, { brand: card.brand })}</p>}
          </div>
        </div>
      </div>
    );
  } else if (card?.kind === "product") {
    const p = card.product;
    body = (
      <div className="brut-card overflow-hidden">
        <div className="flex items-stretch">
          <div className="flex w-32 shrink-0 items-center justify-center bg-[#f6f1e8] sm:w-40" aria-hidden>
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={p.image} alt="" className="h-28 w-auto object-contain drop-shadow-[0_12px_10px_rgba(36,24,15,0.25)] sm:h-32" loading="lazy" />
          </div>
          <div className="min-w-0 flex-1 p-4">
            <div className="flex flex-wrap items-center gap-2">
              {tag}
              <span className="text-xs text-muted">{words?.title ?? `${s.colourTitle} · ${card.brand}`}</span>
            </div>
            <p className="mt-2 text-[15px]">{words?.day ?? s.day[card.planet as keyof typeof s.day]}</p>
            <p className="mt-1 text-sm text-muted">
              <span className="mr-1.5 inline-block h-2.5 w-2.5 rounded-full align-middle ring-1 ring-line" style={{ background: p.swatch }} aria-hidden />
              {words?.product ?? `${p.name}, ${p.roast.toLowerCase()} Pilates grip socks`}
            </p>
            <p className="mt-1 text-xs text-muted">{words?.offer ?? f(card.shipsHere ? s.offer : s.offerAbroad, { price: p.price, code: card.code })}</p>
            <div className="mt-3 flex flex-wrap items-center gap-x-4 gap-y-2">
              <a href={go(p.id)} target="_blank" rel="sponsored noopener" className="brut-btn brut-btn-primary brut-btn-arrow min-h-[44px] px-4 text-sm">
                {words?.shop ?? f(s.shop, { name: p.name })}
              </a>
              {signedIn && (
                <button type="button" onClick={() => void send({ hide: true }, s.hidden)} className="min-h-[44px] text-xs text-muted underline underline-offset-2 hover:text-fg">
                  {s.hide}
                </button>
              )}
              <button type="button" onClick={() => setWhy((w) => !w)} aria-expanded={why} className="min-h-[44px] text-xs text-muted underline underline-offset-2 hover:text-fg">
                {s.why}
              </button>
            </div>
            {why && <p className="mt-2 text-xs text-muted">{f(s.whyText, { brand: card.brand })}</p>}
          </div>
        </div>
      </div>
    );
  }
  return (
    <div ref={ref} className={className} aria-label={s.label}>
      {body}
    </div>
  );
}
