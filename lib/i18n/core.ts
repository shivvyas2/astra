import type { Messages } from "./en";
import { englishForRegion, intlLocale, languageForLocale, localeTag, type Locale } from "./config";
import { scriptForLanguage, type NameScript } from "@/lib/astrology/nameScript";

/**
 * The small i18n layer: typed dictionaries (en.ts is the source of keys; hi
 * and gu are typed against it, so a missing key fails tsc), `{name}`
 * interpolation, and `{ one, other }` plurals chosen by Intl.PluralRules.
 *
 * Client-safe and dictionary-free: the server picks one dictionary per
 * request and hands it to the client provider, so a page never ships all
 * three.
 */

/** A string that changes with a count; `{count}` is filled in like any other value. */
export type Plural = { one: string; other: string };
export type Params = Record<string, string | number>;

/** Every leaf as a plain string, so hi and gu can hold their own words. */
export type Widen<T> = T extends string
  ? string
  : T extends readonly (infer U)[]
    ? readonly Widen<U>[]
    : T extends object
      ? { readonly [K in keyof T]: Widen<T[K]> }
      : T;

export function isPlural(value: unknown): value is Plural {
  return typeof value === "object" && value !== null && "one" in value && "other" in value;
}

const pluralRules = new Map<Locale, Intl.PluralRules>();
function pluralFor(locale: Locale, count: number): keyof Plural {
  let rules = pluralRules.get(locale);
  if (!rules) {
    rules = new Intl.PluralRules(locale);
    pluralRules.set(locale, rules);
  }
  return rules.select(count) === "one" ? "one" : "other";
}

/** Fills `{name}` from `params`; a plural picks its form from `params.count`. */
export function format(locale: Locale, template: string | Plural, params: Params = {}): string {
  const text = isPlural(template) ? template[pluralFor(locale, Number(params.count ?? 0))] : template;
  return text.replace(/\{(\w+)\}/g, (match, key: string) => (key in params ? String(params[key]) : match));
}

export type I18n = {
  locale: Locale;
  /** The names charts are drawn with. */
  names: NameScript;
  t: Messages;
  /** `f(t.chat.askAbout, { name })`. */
  f: (template: string | Plural, params?: Params) => string;
  /** The reader's country (two letters), or null; English dates follow it. */
  region: string | null;
  /** English for that region as the server resolved it (lib/i18n/config.ts englishForRegion), or null. */
  regionTag: string | null;
  /** The Intl locale dates and times are written in: the language, and for English the region. */
  intl: string;
  /**
   * A date in the active language, Western digits, in the reader's order.
   * `english` is the tag English falls back to when the region is unknown.
   */
  date: (value: Date | string, options: Intl.DateTimeFormatOptions, english?: string) => string;
  /** "A, B and C" in the active language. */
  list: (items: string[]) => string;
};

export function createI18n(
  locale: Locale,
  t: Messages,
  names: NameScript = scriptForLanguage(languageForLocale(locale)),
  region: string | null = null,
  /** Pass the server's value in the browser, so both render the same tag. */
  regionTag: string | null = englishForRegion(region),
): I18n {
  return {
    locale,
    names,
    t,
    region,
    regionTag,
    intl: localeTag(locale, regionTag),
    f: (template, params) => format(locale, template, params),
    date: (value, options, english) => {
      const d = typeof value === "string" ? new Date(value) : value;
      return Number.isNaN(d.getTime()) ? "" : d.toLocaleDateString(localeTag(locale, regionTag, english), options);
    },
    list: (items) => new Intl.ListFormat(intlLocale(locale), { style: "long", type: "conjunction" }).format(items),
  };
}
