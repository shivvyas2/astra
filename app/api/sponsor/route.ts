import { createRouteSupabase } from "@/lib/supabase/route";
import { routeI18n } from "@/lib/i18n/route";
import { isPlacement, type SponsorCard } from "@/lib/sponsor/brand";
import { cardFor } from "@/lib/sponsor/store";
import { withCopy, type Copy } from "@/lib/sponsor/copy";
import { readCopy } from "@/lib/sponsor/copyStore";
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
  let text = null;
  if (card) {
    const i18n = await routeI18n(request, db);
    // A dashboard card carries its own words, so only the daily card reads the saved wording.
    text = wordsFor(card, i18n, card.kind === "campaign" ? {} : await readCopy(i18n.locale));
  }
  return Response.json({ card: card?.kind === "campaign" ? asProduct(card) : card, text }, { headers: { "cache-control": "private, no-store" } });
}

/**
 * A dashboard card in the shape the iPhone already draws (a product card whose
 * words all come from the server), so every build since 1.2.1 (40) shows it.
 */
function asProduct(c: Extract<SponsorCard, { kind: "campaign" }>) {
  return { kind: "product", campaign: true, brand: c.brand, url: c.url, product: { id: `c:${c.id}`, image: c.image ?? "", swatch: "#f6f1e8" } };
}

function wordsFor(card: SponsorCard, { t, f }: I18n, copy: Copy) {
  const s = withCopy(t.sponsor, copy);
  const common = { label: s.label, more: s.more, hide: s.hide, hidden: s.hidden, why: s.why, whyText: f(s.whyText, { brand: card.brand }) };
  if (card.kind === "credit") return { ...common, title: f(s.credit, { brand: card.brand }) };
  if (card.kind === "campaign") return { ...common, title: card.brand, day: card.headline, product: card.body ?? undefined, shop: card.button };
  if (card.kind === "ask") {
    return { ...common, title: f(card.clicked ? s.askClicked : s.askSeen, { brand: card.brand }), useful: s.useful, fine: s.fine, annoying: s.annoying, thanks: s.thanks, quiet: s.quiet };
  }
  // The name, then the price with the offer in brackets after it. Builds
  // before 1.2.2 (44) draw `product` as one line; newer ones style the two parts.
  const p = card.product;
  const note = f(card.shipsHere ? s.offer : s.offerAbroad, { price: p.price, code: card.code });
  return { ...common, title: card.brand, day: p.name, price: p.price, note, product: `${p.price} (${note})`, shop: f(s.shop, { name: p.name }) };
}
