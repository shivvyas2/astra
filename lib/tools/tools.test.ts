import { describe, expect, it } from "vitest";
import { parseBirthFields } from "@/lib/profiles/birth";
import { freeKundli, freeMatching } from "./compute";
import { panchangFor } from "./panchang";
import { CITIES, cityBySlug } from "./cities";
import { resetToolsLimitForTests, toolsAllowed } from "./limit";
import { TOOLS, toolPath } from "./paths";
import { splitCharts, writeChart } from "@/lib/lookups/chartBlock";

const birth = (over: Record<string, unknown> = {}) => {
  const r = parseBirthFields({ first_name: "Asha", birth_date: "1999-03-14", birth_time: "06:30", place_name: "Ahmedabad", lat: 23.02, lng: 72.57, timezone: "Asia/Kolkata", ...over }, { requireLastName: false });
  if (!r.ok) throw new Error(r.error);
  return r.value;
};

describe("free kundli", () => {
  it("draws the chart and says what is running", async () => {
    const k = await freeKundli(birth(), "2026-11-28");
    expect(k.chart.kind).toBe("chart");
    expect(k.chart.id).toBe("D1");
    expect(k.lagna).toBe(k.chart.kind === "chart" ? k.chart.houses[0].sign : "");
    expect(k.planets).toHaveLength(9);
    expect(k.dasha?.mahadasha).toBeTruthy();
    expect(typeof k.mangal).toBe("boolean");
    expect(k.sadeSati.now ? k.sadeSati.to : k.sadeSati.from).toMatch(/^\d{4}-\d{2}-\d{2}$/);
    expect(splitCharts(writeChart("D1", "Asha", k.chart.kind === "chart" ? k.chart.houses : []))[0]).toEqual(k.chart);
  });
  it("without a birth time, draws from the Moon and claims no lagna", async () => {
    const k = await freeKundli(birth({ birth_time_known: "false" }));
    expect(k.lagna).toBeNull();
    expect(k.chart.id).toBe("Moon");
    expect(k.timeKnown).toBe(false);
  });
  it("works for a child", () => {
    expect(parseBirthFields({ first_name: "A", birth_date: "2024-01-01", birth_time: "06:30", place_name: "X", lat: 1, lng: 1, timezone: "UTC" }, { requireLastName: false }).ok).toBe(true);
  });
});

it("matches two people out of 36, with every koota", async () => {
  const r = await freeMatching(birth(), birth({ first_name: "Kabir", birth_date: "1994-01-09", birth_time: "11:20" }));
  expect(r.guna.total).toBeGreaterThanOrEqual(0);
  expect(r.guna.total).toBeLessThanOrEqual(36);
  expect(r.guna.kootas).toHaveLength(8);
  expect(r.people.them.name).toBe("Kabir");
});

describe("panchang", () => {
  it("has a day for every listed city", { timeout: 60_000 }, async () => {
    for (const c of CITIES) {
      const p = await panchangFor(c, (await import("luxon")).DateTime.fromISO("2026-11-28T12:00:00Z") as never);
      expect(p, c.slug).not.toBeNull();
      expect(p!.choghadiya).toHaveLength(8);
      expect(p!.sunrise < p!.sunset).toBe(true);
    }
  });
  it("finds cities by slug only", () => {
    expect(cityBySlug("ahmedabad")?.gu).toBe("અમદાવાદ");
    expect(cityBySlug("../etc")).toBeNull();
    expect(new Set(CITIES.map((c) => c.slug)).size).toBe(CITIES.length);
  });
});

it("asks a script to slow down, and nobody else", () => {
  resetToolsLimitForTests();
  const now = 1_000_000;
  for (let i = 0; i < 20; i++) expect(toolsAllowed("1.2.3.4", now)).toBe(true);
  expect(toolsAllowed("1.2.3.4", now)).toBe(false);
  expect(toolsAllowed("5.6.7.8", now)).toBe(true);
  expect(toolsAllowed("1.2.3.4", now + 61_000)).toBe(true);
  expect(toolsAllowed(null, now)).toBe(true);
});

it("has a page per tool per language", () => {
  expect(TOOLS.map((t) => toolPath(t, "hi"))).toEqual(["/hi/kundli", "/hi/kundli-matching", "/hi/panchang"]);
  expect(toolPath("panchang", "en")).toBe("/panchang");
});
