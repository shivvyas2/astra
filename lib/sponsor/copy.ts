import { isLocale, type Locale } from "@/lib/i18n/config";

/**
 * The words of the daily sponsor card that an admin can change from
 * /admin/sponsor without a deploy. Client-safe: the form, the preview and the
 * server all use the same list of lines and the same checks.
 *
 * A line that has not been changed uses the wording in lib/i18n.
 */
export const PLANETS = ["Moon", "Mars", "Mercury", "Jupiter", "Venus", "Saturn", "Sun"] as const;
export type Planet = (typeof PLANETS)[number];
const WEEKDAY: Record<Planet, string> = { Moon: "Monday", Mars: "Tuesday", Mercury: "Wednesday", Jupiter: "Thursday", Venus: "Friday", Saturn: "Saturday", Sun: "Sunday" };

/** The product line has no entry in lib/i18n; this is what it has always said. */
export const PRODUCT_LINE = "{name}, {roast} Pilates grip socks";

export type CopyField = {
  key: string;
  label: string;
  /** What the line is for, in words for the admin. */
  hint: string;
  max: number;
  /** The `{names}` this line may use; the app fills them in. */
  uses: readonly string[];
  long?: boolean;
};

export const COPY_FIELDS: readonly CopyField[] = [
  { key: "shop", label: "Button", hint: "What the button says.", max: 40, uses: ["name"] },
  { key: "colourTitle", label: "Small title", hint: "Shown beside the brand, above the day's line.", max: 40, uses: [] },
  { key: "product", label: "Product line", hint: "Names the sock under the day's line.", max: 120, uses: ["name", "roast"] },
  { key: "offer", label: "Offer line, where the socks ship", hint: "Price and discount, for people in the US.", max: 160, uses: ["price", "code"], long: true },
  { key: "offerAbroad", label: "Offer line, everywhere else", hint: "Says plainly that they ship only in the US.", max: 220, uses: ["price", "code"], long: true },
  { key: "credit", label: "Thank-you line in Profile", hint: "The one-line credit, with no product.", max: 160, uses: ["brand"] },
  ...PLANETS.map((p) => ({ key: `day.${p}`, label: `${WEEKDAY[p]} (${p})`, hint: `The line shown on ${WEEKDAY[p]}s.`, max: 120, uses: [] as readonly string[] })),
];

const FIELD = new Map(COPY_FIELDS.map((field) => [field.key, field]));
export const isCopyKey = (key: string) => FIELD.has(key);

/** Changed lines, by key. */
export type Copy = Record<string, string>;

/** The part of the dictionary the card's words come from. */
type SponsorWords = { shop: string; colourTitle: string; offer: string; offerAbroad: string; credit: string; day: Record<string, string> };

/** The built-in wording for every editable line, by key. */
export function defaultsFor(s: SponsorWords): Copy {
  const out: Copy = { shop: s.shop, colourTitle: s.colourTitle, product: PRODUCT_LINE, offer: s.offer, offerAbroad: s.offerAbroad, credit: s.credit };
  for (const p of PLANETS) out[`day.${p}`] = s.day[p];
  return out;
}

/** The card's words with the admin's changes laid over them. Unknown keys and empty values are ignored. */
export function withCopy<T extends SponsorWords>(s: T, copy: Copy): T & { productLine: string } {
  const pick = (key: string, fallback: string) => {
    const value = copy[key];
    return typeof value === "string" && value.trim() ? value : fallback;
  };
  const day: Record<string, string> = { ...s.day };
  for (const p of PLANETS) day[p] = pick(`day.${p}`, s.day[p]);
  return {
    ...s,
    shop: pick("shop", s.shop),
    colourTitle: pick("colourTitle", s.colourTitle),
    offer: pick("offer", s.offer),
    offerAbroad: pick("offerAbroad", s.offerAbroad),
    credit: pick("credit", s.credit),
    day,
    productLine: pick("product", PRODUCT_LINE),
  };
}

export type CopyChange = { locale: Locale; set: Copy; clear: string[] };

/**
 * The wording form, checked. A filled line is saved; an empty one goes back
 * to the built-in wording. Returns what is wrong, in words for the admin.
 */
export function parseCopy(form: { get(name: string): FormDataEntryValue | null }): { ok: true; value: CopyChange } | { ok: false; error: string } {
  const locale = String(form.get("locale") ?? "");
  if (!isLocale(locale)) return { ok: false, error: "Pick a language." };
  const set: Copy = {};
  const clear: string[] = [];
  for (const field of COPY_FIELDS) {
    const raw = form.get(field.key);
    if (raw === null) continue; // not on the form: leave it as it is
    const value = String(raw).replace(/\s+/g, " ").trim();
    if (!value) {
      clear.push(field.key);
      continue;
    }
    if (value.length > field.max) return { ok: false, error: `${field.label}: up to ${field.max} characters.` };
    const unknown = [...value.matchAll(/\{(\w*)\}/g)].map((m) => m[1]).find((name) => !field.uses.includes(name));
    if (unknown !== undefined) {
      const can = field.uses.length ? `It can use ${field.uses.map((u) => `{${u}}`).join(" and ")}.` : "This line has nothing to fill in, so leave the curly brackets out.";
      return { ok: false, error: `${field.label}: {${unknown}} is not something the app can fill in here. ${can}` };
    }
    set[field.key] = value;
  }
  return { ok: true, value: { locale, set, clear } };
}
