import { createRouteSupabase } from "@/lib/supabase/route";
import { routeI18n } from "@/lib/i18n/route";
import { isPlacement, type SponsorCard } from "@/lib/sponsor/brand";
import { cardFor } from "@/lib/sponsor/store";
import type { I18n } from "@/lib/i18n/core";

/**
 * The sponsor card for this person and place, or null, with its words already
 * in their language: the iPhone draws exactly this, so new wording or a new
 * product needs no app update.
 */
export async function GET(request: Request) {
  const placement = new URL(request.url).searchParams.get("placement");
  if (!isPlacement(placement)) return Response.json({ error: "placement" }, { status: 400 });
  const db = await createRouteSupabase(request);
  const { data: { user } } = await db.auth.getUser();
  const card = await cardFor({ userId: user?.id ?? null, country: request.headers.get("x-vercel-ip-country"), placement });
  return Response.json({ card, text: card ? wordsFor(card, await routeI18n(request, db)) : null }, { headers: { "cache-control": "private, no-store" } });
}

function wordsFor(card: SponsorCard, { t, f }: I18n) {
  const s = t.sponsor;
  const common = { label: s.label, hide: s.hide, hidden: s.hidden, why: s.why, whyText: f(s.whyText, { brand: card.brand }) };
  if (card.kind === "credit") return { ...common, title: f(s.credit, { brand: card.brand }) };
  if (card.kind === "ask") {
    return { ...common, title: f(card.clicked ? s.askClicked : s.askSeen, { brand: card.brand }), useful: s.useful, fine: s.fine, annoying: s.annoying, thanks: s.thanks, quiet: s.quiet };
  }
  const p = card.product;
  return {
    ...common,
    title: `${s.colourTitle} · ${card.brand}`,
    day: s.day[card.planet as keyof typeof s.day],
    product: `${p.name}, ${p.roast.toLowerCase()} Pilates grip socks`,
    offer: f(card.shipsHere ? s.offer : s.offerAbroad, { price: p.price, code: card.code }),
    shop: f(s.shop, { name: p.name }),
  };
}
