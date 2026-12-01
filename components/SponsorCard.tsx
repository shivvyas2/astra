"use client";
import { useEffect, useRef, useState } from "react";
import { useI18n } from "@/lib/i18n/client";
import type { Placement, SponsorCard as Card } from "@/lib/sponsor/brand";

type Rating = "useful" | "fine" | "annoying";
/** A card sent from the dashboard arrives as a product card too; either way the words come with it. */
type Wire = Exclude<Card, { kind: "campaign" }> | { kind: "product"; campaign: true; brand: string; url: string; product: { id: string; image: string } };
type Words = { title?: string; day?: string; product?: string; shop?: string };

/**
 * The sponsor that keeps Astrya free: a product card where they deliver, a
 * thank-you line everywhere else, and once in a while a question in its place.
 * The words come from the server with the card, so wording changed in
 * /admin/sponsor shows here too.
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
  const [more, setMore] = useState(false);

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
  } else if (card?.kind === "product") {
    // Drawn like any other row in the app: a small picture, two lines and a
    // quiet link. No slab of colour and no big button; the label still says what it is.
    const link = "min-h-[44px] text-xs text-muted underline underline-offset-2 hover:text-fg";
    body = (
      <div className="brut-card p-3">
        <div className="flex items-center gap-3">
          <a href={go(card.product.id)} target="_blank" rel="sponsored noopener" className="group flex min-w-0 flex-1 items-center gap-3">
            <span className="flex h-16 w-16 shrink-0 items-center justify-center rounded-2xl bg-[#f6f1e8] p-1.5" aria-hidden>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={card.product.image} alt="" className="max-h-full w-auto object-contain" loading="lazy" />
            </span>
            <span className="min-w-0">
              <span className="block text-xs text-muted">{s.label} · {card.brand}</span>
              <span className="mt-0.5 block text-[15px]">{words?.day}</span>
              {words?.product && <span className="block text-sm text-muted">{words.product}</span>}
              <span className="mt-1 block text-sm font-medium group-hover:underline">{words?.shop} <span aria-hidden>→</span></span>
            </span>
          </a>
          <button type="button" onClick={() => setMore((m) => !m)} aria-expanded={more} aria-label={s.more} className="flex h-11 w-11 shrink-0 items-center justify-center self-start text-lg leading-none text-muted hover:text-fg">
            <span aria-hidden>⋯</span>
          </button>
        </div>
        {more && (
          <div className="flex flex-wrap items-center gap-x-4 pl-[76px]">
            {signedIn && (
              <button type="button" onClick={() => void send({ hide: true }, s.hidden)} className={link}>
                {s.hide}
              </button>
            )}
            <button type="button" onClick={() => setWhy((w) => !w)} aria-expanded={why} className={link}>
              {s.why}
            </button>
          </div>
        )}
        {more && why && <p className="pb-1 pl-[76px] text-xs text-muted">{f(s.whyText, { brand: card.brand })}</p>}
      </div>
    );
  }
  return (
    <div ref={ref} className={className} aria-label={s.label}>
      {body}
    </div>
  );
}
