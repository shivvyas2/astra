/**
 * Regulars see no sponsor card: a thank-you for coming back, not for any one
 * action. "Regular" counts days, not messages, so one long evening does not
 * make someone a regular and a steady habit does.
 */
export const REGULAR = {
  /** Different days with at least one question in chat. */
  days: 10,
  /** Looking back this many days. */
  windowDays: 30,
  /** The most rows one query returns (Supabase's default cap). */
  rowCap: 1000,
} as const;

/**
 * True when the timestamps of someone's own chat messages span enough
 * different days. Days are UTC dates. A full page of rows means more
 * messages than one query returns: that much use counts as regular.
 */
export function isRegular(sentAt: string[]): boolean {
  if (sentAt.length >= REGULAR.rowCap) return true;
  return new Set(sentAt.map((iso) => iso.slice(0, 10))).size >= REGULAR.days;
}
