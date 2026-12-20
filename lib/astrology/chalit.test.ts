import { describe, it, expect } from "vitest";
import { chalit, chalitMiddles } from "./chalit";
import type { Chart } from "./types";

describe("chalitMiddles", () => {
  it("gives equal houses when the Midheaven is square the Ascendant", () => {
    expect(chalitMiddles(100, 10)).toEqual([100, 130, 160, 190, 220, 250, 280, 310, 340, 10, 40, 70]);
  });
  it("stretches and squeezes the quadrants otherwise", () => {
    expect(chalitMiddles(100, 340)).toEqual([100, 120, 140, 160, 200, 240, 280, 300, 320, 340, 20, 60]);
  });
  it("wraps past 360", () => {
    expect(chalitMiddles(10, 280)).toEqual([10, 40, 70, 100, 130, 160, 190, 220, 250, 280, 310, 340]);
  });
  it("refuses a Midheaven outside the arc (births near the poles)", () => {
    expect(chalitMiddles(100, 100)).toBeNull();
    expect(chalitMiddles(100, 200)).toBeNull(); // 260° behind
  });
});

describe("chalit", () => {
  const houses = [100, 0, 0, 0, 0, 0, 0, 0, 0, 340, 0, 0];
  const chart: Chart = {
    tradition: "vedic",
    ascendant: { sign: "Cancer", degree: 10 },
    houses,
    planets: [
      { name: "Sun", sign: "Gemini", degree: 21, house: 12, retrograde: false },
      { name: "Moon", sign: "Cancer", degree: 25, house: 1, retrograde: false },
      { name: "Mars", sign: "Cancer", degree: 5, house: 1, retrograde: false },
    ],
    moonSign: "Cancer",
    sunSign: "Gemini",
  };

  it("builds the house spans around each middle", () => {
    const c = chalit(chart)!;
    expect(c.houses).toHaveLength(12);
    expect(c.houses[0]).toEqual({ house: 1, start: 80, middle: 100, end: 110 });
    expect(c.houses[1].start).toBe(110);
    expect(c.houses[1].end).toBe(130);
  });

  it("moves a planet into the house its longitude falls in", () => {
    const [sun, moon, mars] = chalit(chart)!.planets;
    expect(sun).toEqual({ name: "Sun", house: 1, rashiHouse: 12, moved: true });
    expect(moon).toEqual({ name: "Moon", house: 2, rashiHouse: 1, moved: true });
    expect(mars).toEqual({ name: "Mars", house: 1, rashiHouse: 1, moved: false });
  });

  it("puts every longitude in exactly one house", () => {
    const c = chalit(chart)!;
    for (let lon = 0; lon < 360; lon += 0.5) {
      const hits = c.houses.filter((h) => {
        const span = (((h.end - h.start) % 360) + 360) % 360;
        return (((lon - h.start) % 360) + 360) % 360 < span;
      });
      expect(hits).toHaveLength(1);
    }
  });

  it("returns null for a Western chart", () => {
    expect(chalit({ ...chart, tradition: "western" })).toBeNull();
  });
  it("returns null when the birth time is unknown", () => {
    expect(chalit({ ...chart, timeKnown: false })).toBeNull();
  });
  it("returns null without twelve houses", () => {
    expect(chalit({ ...chart, houses: [100, 340] })).toBeNull();
  });
});
