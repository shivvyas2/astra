import { DateTime } from "luxon";

/**
 * "12 Mar 2027": how the timing engine writes a date into its own English
 * text. Its own module so the browser can import it (lib/i18n/astro.ts
 * engineText finds these dates and writes them in the reader's order).
 */
export function engineDate(iso: string): string {
  return DateTime.fromISO(iso).toFormat("d LLL yyyy");
}
