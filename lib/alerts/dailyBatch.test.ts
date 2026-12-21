import { describe, expect, it, vi } from "vitest";
import { DateTime } from "luxon";

vi.mock("@/lib/anthropic", () => ({ anthropic: () => ({}), READING_MODEL: "claude-sonnet-5-5" }));
vi.mock("@/lib/usage/record", () => ({ trackUsage: () => undefined }));

const { aheadSlot, customIdFor, LEAD_HOURS } = await import("./dailyBatch");

const at = (iso: string) => DateTime.fromISO(iso, { zone: "Asia/Kolkata" });

describe("aheadSlot", () => {
  it("queues the morning reading up to two hours before 7", () => {
    expect(LEAD_HOURS).toBe(2);
    expect(aheadSlot(at("2026-12-22T05:10"))).toMatchObject({ slot: "morning" });
    expect(aheadSlot(at("2026-12-22T06:40"))?.opens.toISO()).toContain("2026-12-22T07:00");
    expect(aheadSlot(at("2026-12-22T04:59"))).toBeNull();
  });

  it("leaves an open window to the live path", () => {
    expect(aheadSlot(at("2026-12-22T07:05"))).toBeNull();
    expect(aheadSlot(at("2026-12-22T20:30"))).toBeNull();
  });

  it("queues the night reading before 20", () => {
    expect(aheadSlot(at("2026-12-22T18:15"))).toMatchObject({ slot: "night" });
    expect(aheadSlot(at("2026-12-22T19:59"))).toMatchObject({ slot: "night" });
  });

  it("dates a morning queued before midnight for the next day", () => {
    // 23:30 is not within two hours of 7, but a 5:30 run on the 23rd is the 23rd.
    expect(aheadSlot(at("2026-12-23T05:30"))?.opens.toFormat("yyyy-LL-dd")).toBe("2026-12-23");
  });
});

describe("customIdFor", () => {
  it("fits the batch API's id rule", () => {
    const id = customIdFor("1e8563cf-4856-4fff-9da5-44736c8a70d0", "2026-12-22", "morning");
    expect(id).toMatch(/^[a-zA-Z0-9_-]{1,64}$/);
    expect(id).toBe("1e8563cf48564fff9da544736c8a70d0_20261222_morning");
  });
});
