import { describe, it, expect, vi, beforeEach } from "vitest";

const { getUser, createRouteSupabase, transitAt } = vi.hoisted(() => {
  const getUser = vi.fn();
  return {
    getUser,
    createRouteSupabase: vi.fn(async () => ({ auth: { getUser } })),
    transitAt: vi.fn(),
  };
});

vi.mock("@/lib/supabase/route", () => ({ createRouteSupabase }));
vi.mock("@/lib/astrology/transits", () => ({ transitAt }));

import { GET } from "@/app/api/charts/transit/route";

const call = (query = "") => GET(new Request(`https://astra.shivvyas.com/api/charts/transit${query}`));
const SKY = { at: "2026-06-01T00:00:00.000Z", planets: [] };

beforeEach(() => {
  getUser.mockReset();
  transitAt.mockReset();
  vi.restoreAllMocks();
  getUser.mockResolvedValue({ data: { user: { id: "user-1" } } });
});

describe("GET /api/charts/transit", () => {
  it("rejects an unauthenticated caller", async () => {
    getUser.mockResolvedValue({ data: { user: null } });
    const res = await call("?at=2026-06-01T00:00:00Z");
    expect(res.status).toBe(401);
    expect(transitAt).not.toHaveBeenCalled();
  });

  it.each([
    ["", "missing"],
    ["?at=banana", "unparseable"],
    ["?at=2500-01-01T00:00:00Z", "after 2100"],
    ["?at=1899-12-31T23:59:59Z", "before 1900"],
  ])("rejects %s (%s)", async (query) => {
    const res = await call(query);
    expect(res.status).toBe(400);
    expect(await res.json()).toEqual({ error: "That date could not be read." });
    expect(transitAt).not.toHaveBeenCalled();
  });

  it("returns the sky at the parsed instant, cached for an hour", async () => {
    transitAt.mockResolvedValue(SKY);
    const res = await call("?at=2026-06-01T00:00:00Z");
    expect(res.status).toBe(200);
    expect(res.headers.get("Cache-Control")).toBe("private, max-age=3600");
    expect(await res.json()).toEqual(SKY);
    expect(transitAt).toHaveBeenCalledWith(new Date("2026-06-01T00:00:00Z"));
  });

  it("answers 500 with a plain message when the sky cannot be worked out", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    transitAt.mockRejectedValue(new Error("ephemeris failed"));
    const res = await call("?at=2026-06-01T00:00:00Z");
    expect(res.status).toBe(500);
    expect(await res.json()).toEqual({ error: "Charts could not be worked out. Try again." });
  });
});
