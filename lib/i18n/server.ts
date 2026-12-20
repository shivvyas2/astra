import "server-only";
import { cache } from "react";
import { cookies, headers } from "next/headers";
import { createServerSupabase } from "@/lib/supabase/server";
import { isReadingLanguage, type ReadingLanguage } from "@/lib/astrology/language";
import { isNameScript, NAMES_COOKIE, scriptForLanguage, type NameScript } from "@/lib/astrology/nameScript";
import { languageForLocale, LOCALE_COOKIE, resolveLocale, type Locale } from "./config";
import { TOOL_PATHS } from "@/lib/tools/paths";
import type { I18n } from "./core";
import { i18nFor, LEGAL } from "./dictionaries";
import { regionFromHeaders, type RequestRegion } from "./region";

/** The path the middleware saw, so the admin dashboard can stay in English. */
export const PATH_HEADER = "x-astrya-path";

/** Supabase keeps the session in `sb-<project>-auth-token` (chunked as .0, .1). */
function hasSession(names: string[]): boolean {
  return names.some((n) => n.startsWith("sb-") && n.includes("-auth-token"));
}

/**
 * The reading language this person stored, or null when signed out, before
 * intake, or before migration 0017. Unlike loadReadingLanguage this tells
 * "chose English" from "has not chosen", so a visitor's cookie still counts
 * until there is a profile.
 */
const storedLanguage = cache(async (): Promise<ReadingLanguage | null> => {
  try {
    const db = await createServerSupabase();
    const { data, error } = await db.from("birth_profiles").select("reading_language").maybeSingle();
    if (error) return null;
    const value = (data as { reading_language?: unknown } | null)?.reading_language;
    return isReadingLanguage(value) ? value : null;
  } catch {
    return null;
  }
});

/** The active locale, worked out once per request. */
export const getLocale = cache(async (): Promise<Locale> => {
  const [jar, head] = await Promise.all([cookies(), headers()]);
  const path = head.get(PATH_HEADER) ?? "";
  if (path.startsWith("/admin")) return "en";
  // The free tools have a page per language, so search engines can find each.
  const prefixed = /^\/(hi|gu)(\/|$)/.exec(path)?.[1];
  if (prefixed) return prefixed as Locale;
  if (TOOL_PATHS.some((p) => path === p)) return "en";
  // Only a request with a session can have a stored language; skip the
  // query for every signed-out visitor.
  const stored = hasSession(jar.getAll().map((c) => c.name)) ? await storedLanguage() : null;
  return resolveLocale({
    stored,
    cookie: jar.get(LOCALE_COOKIE)?.value ?? null,
    acceptLanguage: head.get("accept-language"),
  });
});

/** The names charts are drawn with: their own choice, else their language's. */
export const getNames = cache(async (): Promise<NameScript> => {
  const jar = await cookies();
  const chosen = jar.get(NAMES_COOKIE)?.value;
  if (isNameScript(chosen)) return chosen;
  const locale = await getLocale();
  // "Sanskrit terms" reads in English, so the locale alone cannot say it.
  const stored = hasSession(jar.getAll().map((c) => c.name)) ? await storedLanguage() : null;
  return stored === "sanskrit" ? "sanskrit" : scriptForLanguage(languageForLocale(locale));
});

/**
 * Where this request comes from (lib/i18n/region.ts): the country dates are
 * ordered for and the zone instants are shown in. Reads the same headers
 * getLocale already does, so a page that uses it was dynamic before.
 */
export const getRegion = cache(async (): Promise<RequestRegion> => regionFromHeaders(await headers()));

/** `const { t, f } = await getI18n()` in a server component or route handler. */
export const getI18n = cache(async (): Promise<I18n> => i18nFor(await getLocale(), await getNames(), (await getRegion()).region));

export async function getLegal() {
  const locale = await getLocale();
  return { locale, legal: LEGAL[locale] };
}
