import { describe, it, expect, vi, beforeEach, beforeAll } from "vitest";
import { computeChart } from "@/lib/astrology/chart";
import type { Chart } from "@/lib/astrology/types";
import { BIRTH_NORTH } from "@/lib/charts/fixtures/birth";
import { CHART_SET_VERSION } from "@/lib/charts/set";

const { getUser, createRouteSupabase, getBirthProfile } = vi.hoisted(() => {
  const getUser = vi.fn();
  return {
    getUser,
    createRouteSupabase: vi.fn(async () => ({ auth: { getUser } })),
    getBirthProfile: vi.fn(),
  };
});

vi.mock("@/lib/supabase/route", () => ({ createRouteSupabase }));
vi.mock("@/lib/data/birthProfile", () => ({ getBirthProfile }));

import { GET } from "@/app/api/charts/route";

let vedic: Chart;
beforeAll(async () => {
  vedic = await computeChart(BIRTH_NORTH, "vedic");
});

const call = () => GET(new Request("https://astra.shivvyas.com/api/charts"));

beforeEach(() => {
  getUser.mockReset();
  getBirthProfile.mockReset();
  vi.restoreAllMocks();
});

describe("GET /api/charts", () => {
  it("rejects an unauthenticated caller", async () => {
    getUser.mockResolvedValue({ data: { user: null } });
    const res = await call();
    expect(res.status).toBe(401);
    expect(getBirthProfile).not.toHaveBeenCalled();
  });

  it("asks for birth details when there is no stored chart", async () => {
    getUser.mockResolvedValue({ data: { user: { id: "user-1" } } });
    getBirthProfile.mockResolvedValue(null);
    let res = await call();
    expect(res.status).toBe(400);
    expect(await res.json()).toEqual({ error: "Complete your birth details first." });

    getBirthProfile.mockResolvedValue({ chart: null });
    res = await call();
    expect(res.status).toBe(400);
  });

  it("returns the whole chart set, uncached, from the stored Vedic chart", async () => {
    getUser.mockResolvedValue({ data: { user: { id: "user-1" } } });
    getBirthProfile.mockResolvedValue({ chart: { vedic, western: { tradition: "western" } } });
    const res = await call();
    expect(res.status).toBe(200);
    expect(res.headers.get("Cache-Control")).toBe("private, no-store");
    const body = await res.json();
    expect(body.version).toBe(CHART_SET_VERSION);
    expect(body.vargas).toHaveLength(15);
  });

  it("answers 500 with a plain message when the set cannot be built", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    getUser.mockResolvedValue({ data: { user: { id: "user-1" } } });
    getBirthProfile.mockResolvedValue({ chart: { vedic: { tradition: "western" } } });
    const res = await call();
    expect(res.status).toBe(500);
    expect(await res.json()).toEqual({ error: "Charts could not be worked out. Try again." });
    expect(console.error).toHaveBeenCalled();
  });
});
