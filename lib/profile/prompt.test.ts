import { describe, expect, it } from "vitest";
import { showsProfilePrompt } from "./prompt";

const DAY = 24 * 60 * 60 * 1000;
const now = Date.UTC(2026, 11, 20);

describe("when to say a profile is incomplete", () => {
  it("shows when there is no photo and it was never dismissed", () => {
    expect(showsProfilePrompt({ hasPhoto: false, dismissals: 0, lastDismissedMs: null, nowMs: now })).toBe(true);
  });

  it("stays quiet 13 days after one dismissal", () => {
    expect(showsProfilePrompt({ hasPhoto: false, dismissals: 1, lastDismissedMs: now - 13 * DAY, nowMs: now })).toBe(false);
  });

  it("shows again 14 days after one dismissal", () => {
    expect(showsProfilePrompt({ hasPhoto: false, dismissals: 1, lastDismissedMs: now - 14 * DAY, nowMs: now })).toBe(true);
  });

  it("never shows after two dismissals", () => {
    expect(showsProfilePrompt({ hasPhoto: false, dismissals: 2, lastDismissedMs: now - 365 * DAY, nowMs: now })).toBe(false);
  });

  it("never shows when there is a photo", () => {
    expect(showsProfilePrompt({ hasPhoto: true, dismissals: 0, lastDismissedMs: null, nowMs: now })).toBe(false);
  });
});
