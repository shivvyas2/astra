/**
 * The sponsor that keeps Astrya free, and what its card says. Client-safe.
 * Changed here and deployed: the iPhone app draws whatever the server sends,
 * so a new product or offer needs no app update.
 */
export type SponsorProduct = { id: string; name: string; roast: string; price: string; image: string; handle: string; swatch: string };

export const SPONSOR = {
  id: "beansocks",
  name: "BeanSocks",
  site: "https://www.beansocks.co",
  shop: "https://shop.beansocks.co",
  code: "NEW10",
  /** False: only admins see it, to check it before it goes out. Live since 28 Nov 2026. */
  live: true,
  /** Where they deliver. Everyone sees the socks; elsewhere the card says plainly that they ship only here. */
  ships: ["US"],
  products: [
    { id: "espresso", name: "The Espresso", roast: "Dark roast", price: "$13.99", handle: "espresso", image: "https://beansocksco.vercel.app/img/cutouts/espresso.webp", swatch: "#33241b" },
    { id: "latte", name: "The Latte", roast: "Medium roast", price: "$13.99", handle: "latte-pilates-socks", image: "https://beansocksco.vercel.app/img/cutouts/latte.webp", swatch: "#c8975f" },
    { id: "milk", name: "The Milk", roast: "Light roast", price: "$13.99", handle: "ivory-pilates-socks", image: "https://beansocksco.vercel.app/img/cutouts/milk.webp", swatch: "#f4ede1" },
    { id: "fullroast", name: "The Full Roast", roast: "All three", price: "$34.99", handle: "the-full-roast", image: "https://beansocksco.vercel.app/img/cutouts/fullroast.webp", swatch: "#86644d" },
  ] as SponsorProduct[],
} as const;

/**
 * Each weekday's planet and the colour tradition gives it, matched to the
 * nearest roast. Luxon weekday: Monday 1 ... Sunday 7.
 */
export const DAY_PRODUCT: Record<number, { product: string; planet: string; colour: string }> = {
  1: { product: "milk", planet: "Moon", colour: "white" },
  2: { product: "fullroast", planet: "Mars", colour: "strength" },
  3: { product: "latte", planet: "Mercury", colour: "everyday" },
  4: { product: "latte", planet: "Jupiter", colour: "gold" },
  5: { product: "milk", planet: "Venus", colour: "white" },
  6: { product: "espresso", planet: "Saturn", colour: "dark" },
  7: { product: "latte", planet: "Sun", colour: "warm" },
};

export const PLACEMENTS = ["today", "today_ios", "home", "ask", "ask_ios", "kundli_ios", "tool", "profile"] as const;
export type Placement = (typeof PLACEMENTS)[number];
export const isPlacement = (v: unknown): v is Placement => (PLACEMENTS as readonly unknown[]).includes(v);

/** What the card shows. "ask" is the one-time question in its place. */
export type SponsorCard =
  | { kind: "campaign"; id: string; brand: string; headline: string; body: string | null; button: string; url: string; image: string | null }
  | { kind: "product"; product: SponsorProduct; weekday: number; planet: string; colour: string; url: string; code: string; brand: string; shipsHere: boolean }
  | { kind: "credit"; brand: string; url: string }
  | { kind: "ask"; brand: string; clicked: boolean };

/** The shop link with the code applied and Astrya named, so the sponsor can see what came from here. */
export function shopUrl(product: SponsorProduct | null, placement: string): string {
  const to = product ? `/products/${product.handle}` : "/";
  const utm = `utm_source=astrya&utm_medium=app&utm_campaign=sponsor&utm_content=${placement}`;
  return `${SPONSOR.shop}/discount/${SPONSOR.code}?redirect=${encodeURIComponent(`${to}?${utm}`)}`;
}
