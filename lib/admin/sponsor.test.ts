import { describe, expect, it, vi } from "vitest";

vi.mock("server-only", () => ({}));
import { adOf, forAd } from "./sponsor";

const C = "c:11111111-1111-1111-1111-111111111111";
const e = (kind: string, product: string | null, user_id: string | null, created_at: string) => ({ kind, product, user_id, created_at });

describe("one ad's numbers", () => {
  const events = [
    e("view", "espresso", "a", "2026-11-28T10:00:00Z"),
    e("click", "espresso", "a", "2026-11-28T10:01:00Z"),
    e("view", C, "a", "2026-11-29T10:00:00Z"),
    e("hide", null, "a", "2026-11-29T10:05:00Z"),
    e("view", null, "b", "2026-11-29T09:00:00Z"),
    e("feedback", null, "b", "2026-11-29T12:00:00Z"),
    e("click", C, null, "2026-11-29T13:00:00Z"),
    e("hide", null, "z", "2026-11-29T13:00:00Z"),
  ];
  it("tells a sent card from the daily one", () => {
    expect(adOf(C)).toBe(C);
    expect(adOf("espresso")).toBe("daily");
    expect(adOf(null)).toBe("daily");
  });
  it("keeps everything for all ads", () => {
    expect(forAd(events, "all")).toHaveLength(events.length);
  });
  it("gives a hide or an answer to the ad that person last saw", () => {
    expect(forAd(events, C).map((x) => x.kind)).toEqual(["view", "hide", "click"]);
    expect(forAd(events, "daily").map((x) => x.kind)).toEqual(["view", "click", "view", "feedback"]);
  });
});
