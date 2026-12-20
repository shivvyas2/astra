"use client";
import { createContext, useContext, useMemo } from "react";
import type { Locale } from "./config";
import { createI18n, type I18n } from "./core";
import type { Messages } from "./en";
import type { NameScript } from "@/lib/astrology/nameScript";

const I18nContext = createContext<I18n | null>(null);

/**
 * Holds the request's dictionary for client components. The root layout
 * renders it with the one dictionary getLocale picked; a language change
 * refreshes the router, which renders it again with the new one.
 */
export function I18nProvider({
  locale,
  messages,
  names,
  region = null,
  regionTag,
  children,
}: {
  locale: Locale;
  messages: Messages;
  names?: NameScript;
  region?: string | null;
  /**
   * The server's resolved English tag, so the browser never recomputes it
   * with its own locale data. Left out, it is derived from `region`; an
   * explicit null means no region.
   */
  regionTag?: string | null;
  children: React.ReactNode;
}) {
  // The region comes from the server's request, never navigator.language, and
  // its tag is the one the server resolved, so a date reads the same in the
  // server's render and after hydration.
  const value = useMemo(() => createI18n(locale, messages, names, region, regionTag), [locale, messages, names, region, regionTag]);
  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
}

/** `const { t, f } = useI18n()` in a client component. */
export function useI18n(): I18n {
  const value = useContext(I18nContext);
  if (!value) throw new Error("useI18n outside I18nProvider");
  return value;
}
