import type { I18n } from "@/lib/i18n/core";
import { shortDate, timingText } from "@/lib/i18n/astro";
import { ENGLISH_ICS, type IcsWords } from "./ics";

/**
 * The words the key-dates calendar file is written in for this reader
 * (GET /api/timing/ics). English for a reader whose region is unknown is
 * undefined, so the file is exactly the engine's; with a region its dates,
 * and the closing date, are in their order. Hindi and Gujarati use their own
 * words.
 */
export function icsWordsFor(i18n: I18n): IcsWords | undefined {
  const { t, f } = i18n;
  if (i18n.locale === "en") {
    return i18n.regionTag
      ? { ...ENGLISH_ICS, closes: (date) => ENGLISH_ICS.closes(shortDate(i18n, date)), text: (e) => timingText(i18n, e) }
      : undefined;
  }
  return {
    calendarName: t.keyDates.calendarName,
    tone: t.keyDates.tone,
    closes: (date) => f(t.keyDates.windowCloses, { date: shortDate(i18n, date) }),
    computed: t.keyDates.computed,
    text: (e) => timingText(i18n, e),
  };
}
