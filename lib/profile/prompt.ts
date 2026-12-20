export const SNOOZE_DAYS = 14;
export const MAX_DISMISSALS = 2;

const DAY_MS = 24 * 60 * 60 * 1000;

/** Whether to show the "profile is incomplete" card today. Pure: the caller supplies the clock and the stored counts. */
export function showsProfilePrompt(a: {
  hasPhoto: boolean;
  dismissals: number;
  lastDismissedMs: number | null;
  nowMs: number;
}): boolean {
  if (a.hasPhoto) return false;
  if (a.dismissals >= MAX_DISMISSALS) return false;
  if (a.dismissals === 0 || a.lastDismissedMs === null) return true;
  return a.nowMs - a.lastDismissedMs >= SNOOZE_DAYS * DAY_MS;
}
