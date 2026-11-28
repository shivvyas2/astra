import { describe, expect, it } from "vitest";
import { en } from "@/lib/i18n/en";
import { DICTIONARIES } from "@/lib/i18n/dictionaries";
import { LOCALES } from "@/lib/i18n/config";
import { COPY_FIELDS, defaultsFor, parseCopy, PRODUCT_LINE, withCopy } from "./copy";

const form = (o: Record<string, string>) => ({ get: (k: string) => (k in o ? o[k] : null) });

describe("the wording an admin can change", () => {
  it("has a built-in line for every field, in every language", () => {
    for (const locale of LOCALES) {
      const defaults = defaultsFor(DICTIONARIES[locale].sponsor);
      for (const field of COPY_FIELDS) expect(defaults[field.key], `${locale} ${field.key}`).toBeTruthy();
    }
  });

  it("lays changes over the built-in words and leaves the rest alone", () => {
    const s = withCopy(en.sponsor, { shop: "Step into today's colour", "day.Moon": "Mondays are for white.", product: "{name} socks" });
    expect(s.shop).toBe("Step into today's colour");
    expect(s.day.Moon).toBe("Mondays are for white.");
    expect(s.day.Mars).toBe(en.sponsor.day.Mars);
    expect(s.offer).toBe(en.sponsor.offer);
    expect(s.productLine).toBe("{name} socks");
    expect(s.label).toBe(en.sponsor.label);
  });

  it("uses the built-in words for an empty or unknown change", () => {
    const s = withCopy(en.sponsor, { shop: "   ", nonsense: "x" });
    expect(s.shop).toBe(en.sponsor.shop);
    expect(s.productLine).toBe(PRODUCT_LINE);
  });
});

describe("the wording form", () => {
  it("saves filled lines, clears empty ones and skips lines that were not sent", () => {
    const r = parseCopy(form({ locale: "hi", shop: "  आज का   शुभ रंग पहनें ", colourTitle: "" }));
    expect(r).toEqual({ ok: true, value: { locale: "hi", set: { shop: "आज का शुभ रंग पहनें" }, clear: ["colourTitle"] } });
  });

  it("keeps the names the app fills in, and refuses ones it cannot", () => {
    expect(parseCopy(form({ locale: "en", offer: "{price} with {code}" })).ok).toBe(true);
    const wrong = parseCopy(form({ locale: "en", shop: "See {product}" }));
    expect(wrong.ok).toBe(false);
    expect(wrong.ok === false && wrong.error).toContain("{name}");
    expect(parseCopy(form({ locale: "en", colourTitle: "Today {x}" })).ok).toBe(false);
  });

  it("refuses a line that is too long, and a language it does not know", () => {
    expect(parseCopy(form({ locale: "en", shop: "x".repeat(41) })).ok).toBe(false);
    expect(parseCopy(form({ locale: "fr", shop: "Voir" })).ok).toBe(false);
  });
});
