import { describe, it, expect } from "vitest";
import { intlLocale, languageForLocale, localeForLanguage, localeFromAcceptLanguage, resolveLocale } from "./config";
import { createI18n, format } from "./core";
import { messagesFor } from "./dictionaries";

describe("resolveLocale", () => {
  it("puts the stored language first", () => {
    expect(resolveLocale({ stored: "gujarati", cookie: "hi", acceptLanguage: "hi" })).toBe("gu");
    expect(resolveLocale({ stored: "english", cookie: "gu", acceptLanguage: "gu" })).toBe("en");
  });

  it("reads Sanskrit terms as English for the site", () => {
    expect(resolveLocale({ stored: "sanskrit", cookie: "hi" })).toBe("en");
  });

  it("uses the cookie when nothing is stored", () => {
    expect(resolveLocale({ stored: null, cookie: "hi", acceptLanguage: "gu" })).toBe("hi");
  });

  it("ignores a cookie it does not know", () => {
    expect(resolveLocale({ cookie: "fr", acceptLanguage: "gu-IN" })).toBe("gu");
  });

  it("falls back to Accept-Language, then English", () => {
    expect(resolveLocale({ acceptLanguage: "hi-IN,hi;q=0.9,en;q=0.8" })).toBe("hi");
    expect(resolveLocale({ acceptLanguage: "fr-FR,de;q=0.5" })).toBe("en");
    expect(resolveLocale({})).toBe("en");
  });
});

describe("localeFromAcceptLanguage", () => {
  it("takes the supported language the browser ranks highest", () => {
    expect(localeFromAcceptLanguage("en-US,en;q=0.9,hi;q=0.8")).toBe("en");
    expect(localeFromAcceptLanguage("fr;q=1,gu;q=0.7,hi;q=0.6")).toBe("gu");
    expect(localeFromAcceptLanguage("hi;q=0.4, gu;q=0.9")).toBe("gu");
  });

  it("skips refusals and junk", () => {
    expect(localeFromAcceptLanguage("hi;q=0,de")).toBeNull();
    expect(localeFromAcceptLanguage("*")).toBeNull();
    expect(localeFromAcceptLanguage(null)).toBeNull();
  });
});

describe("language and locale", () => {
  it("map one to the other", () => {
    expect(localeForLanguage("hindi")).toBe("hi");
    expect(localeForLanguage("gujarati")).toBe("gu");
    expect(localeForLanguage("english")).toBe("en");
    expect(languageForLocale("gu")).toBe("gujarati");
    expect(languageForLocale("en")).toBe("english");
  });

  it("formats dates with Western digits", () => {
    const d = new Date("2026-11-03T12:00:00Z");
    for (const locale of ["hi", "gu"] as const) {
      const text = d.toLocaleDateString(intlLocale(locale), { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" });
      expect(text).toContain("2026");
      expect(text).toMatch(/\b3\b/);
    }
  });
});

describe("intlLocale and the reader's region", () => {
  const d = new Date("2026-12-18T12:00:00Z");
  const long = (tag: string) => d.toLocaleDateString(tag, { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" });
  const numeric = (tag: string) => d.toLocaleDateString(tag, { day: "numeric", month: "numeric", year: "numeric", timeZone: "UTC" });

  it("writes English day first in India", () => {
    expect(intlLocale("en", "IN")).toBe("en-IN");
    expect(long(intlLocale("en", "IN"))).toBe("18 December 2026");
    expect(numeric(intlLocale("en", "IN"))).toBe("18/12/2026");
  });

  it("writes English month first in the United States", () => {
    expect(long(intlLocale("en", "US"))).toBe("December 18, 2026");
    expect(numeric(intlLocale("en", "US"))).toBe("12/18/2026");
  });

  it("is as before with no region", () => {
    expect(intlLocale("en")).toBe("en-US");
    expect(intlLocale("en", null)).toBe("en-US");
    expect(intlLocale("en", null, "en-GB")).toBe("en-GB");
  });

  it("uses world English, day first, for a country Intl has no English for", () => {
    for (const region of ["CN", "BR", "KR", "ZZ"]) {
      expect(intlLocale("en", region), region).toBe("en-001");
      expect(intlLocale("en", region, "en-GB"), region).toBe("en-001");
      expect(long(intlLocale("en", region)), region).toBe("18 December 2026");
    }
  });

  it("leaves Hindi and Gujarati as they are for any region", () => {
    for (const region of [undefined, null, "IN", "US", "GB"]) {
      expect(intlLocale("hi", region)).toBe("hi-IN-u-nu-latn");
      expect(intlLocale("gu", region)).toBe("gu-IN-u-nu-latn");
    }
  });

  it("reaches i18n.date and list through createI18n", () => {
    const at = "2026-12-18T12:00:00Z";
    const opts = { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" } as const;
    expect(createI18n("en", messagesFor("en"), undefined, "IN").date(at, opts)).toBe("18 December 2026");
    expect(createI18n("en", messagesFor("en"), undefined, "US").date(at, opts)).toBe("December 18, 2026");
    expect(createI18n("en", messagesFor("en")).date(at, opts)).toBe("December 18, 2026");
    expect(createI18n("en", messagesFor("en"), undefined, "IN").region).toBe("IN");
  });

  it("uses the tag the server resolved, not the browser's own", () => {
    // As I18nProvider builds it in the browser: the server's tag wins over a recomputation.
    const i = createI18n("en", messagesFor("en"), undefined, "IN", "en-GB");
    expect(i.intl).toBe("en-GB");
    expect(i.date("2026-12-18T12:00:00Z", { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" })).toBe("18 December 2026");
    expect(createI18n("en", messagesFor("en"), undefined, "CN").regionTag).toBe("en-001");
    expect(createI18n("en", messagesFor("en")).regionTag).toBeNull();
  });
});

describe("format", () => {
  it("fills placeholders and leaves unknown ones", () => {
    expect(format("en", "Hello, {name} {x}", { name: "Asha" })).toBe("Hello, Asha {x}");
  });

  it("picks the plural form by count", () => {
    const p = { one: "{count} day", other: "{count} days" };
    expect(format("en", p, { count: 1 })).toBe("1 day");
    expect(format("en", p, { count: 3 })).toBe("3 days");
  });
});
