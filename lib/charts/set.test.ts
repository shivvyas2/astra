import fs from "node:fs";
import path from "node:path";
import { beforeAll, describe, expect, it } from "vitest";
import { computeChart } from "../astrology/chart";
import type { Chart } from "../astrology/types";
import { VARGAS } from "../astrology/vargas";
import { BIRTH_NORTH, BIRTH_NORTH_NO_TIME, BIRTH_SOUTH } from "./fixtures/birth";
import { buildChartSet } from "./set";

let north: Chart;
let noTime: Chart;
let south: Chart;

beforeAll(async () => {
  north = await computeChart(BIRTH_NORTH, "vedic");
  noTime = await computeChart(BIRTH_NORTH_NO_TIME, "vedic");
  south = await computeChart(BIRTH_SOUTH, "vedic");
});

function fixture(name: string, value: unknown) {
  const file = path.join(__dirname, "fixtures", name);
  const json = JSON.parse(JSON.stringify(value));
  if (process.env.UPDATE_FIXTURES === "1") {
    fs.writeFileSync(file, JSON.stringify(json, null, 2) + "\n");
    return;
  }
  expect(json).toEqual(JSON.parse(fs.readFileSync(file, "utf8")));
}

describe("buildChartSet", () => {
  it("holds all fifteen divisional charts in order, the totals and the houses", () => {
    const set = buildChartSet(north);
    expect(set.timeKnown).toBe(true);
    expect(set.vargas.map((v) => v.varga)).toEqual([...VARGAS]);
    expect(set.ashtakavarga!.sarva.reduce((a, b) => a + b, 0)).toBe(337);
    expect(set.chalit!.houses).toHaveLength(12);
  });
  it("keeps only the birth chart when the time is unknown", () => {
    const set = buildChartSet(noTime);
    expect(set.timeKnown).toBe(false);
    expect(set.vargas).toEqual([]);
    expect(set.ashtakavarga).toBeNull();
    expect(set.chalit).toBeNull();
    expect(set.chart).toBeDefined();
  });
  it("builds for a southern-hemisphere birth", () => {
    const set = buildChartSet(south);
    expect(set.chalit!.houses).toHaveLength(12);
    expect(set.chalit!.planets).toHaveLength(9);
    for (const p of set.chalit!.planets) {
      expect(p.house).toBeGreaterThanOrEqual(1);
      expect(p.house).toBeLessThanOrEqual(12);
    }
  });
  it("rounds the house longitudes to two decimals", () => {
    for (const h of buildChartSet(north).chalit!.houses) for (const n of [h.start, h.middle, h.end]) expect(Math.round(n * 100) / 100).toBe(n);
  });
  it("refuses a chart that is not Vedic", async () => {
    const western = await computeChart(BIRTH_NORTH, "western");
    expect(() => buildChartSet(western)).toThrow("Vedic");
  });
  // Confirmed against an independent calculation on 2026-12-20; see
  // docs/design/2026-12-20-charts-reference-check.md.
  it("keeps the values an independent calculation agreed with", () => {
    const set = buildChartSet(north);
    const varga = (name: string) => set.vargas.find((v) => v.varga === name)!;
    const signIn = (name: string, planet: string) => varga(name).planets.find((p) => p.name === planet)!.sign;
    expect(varga("D9").ascendant).toBe("Aries");
    expect(varga("D10").ascendant).toBe("Virgo");
    expect(signIn("D9", "Sun")).toBe("Gemini");
    expect(signIn("D9", "Moon")).toBe("Libra");
    expect(signIn("D9", "Saturn")).toBe("Pisces");
    expect(set.ashtakavarga!.sarva[8]).toBe(39); // Sagittarius
    const moon = set.chalit!.planets.find((p) => p.name === "Moon")!;
    expect(moon.house).toBe(12);
    expect(moon.rashiHouse).toBe(1);
  });
  it("matches the fixture the iPhone tests decode", () => {
    fixture("chart-set.json", buildChartSet(north));
  });
  it("matches the time-unknown fixture", () => {
    fixture("chart-set-time-unknown.json", buildChartSet(noTime));
  });
});
