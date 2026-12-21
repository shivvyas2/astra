import { describe, expect, it } from "vitest";
import { describeHome, parseResidenceInput, placeForToday, type Residence } from "./residence";

// Invented people and places; never real users' details.
const birth = { place_name: "Pune, Maharashtra, India", lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata" };
const home = (over: Partial<Residence> = {}): Residence => ({
  placeName: "Toronto, Ontario, Canada",
  lat: 43.65,
  lng: -79.38,
  timezone: "America/Toronto",
  sinceYear: 2021,
  createdAt: "2026-12-01T10:00:00Z",
  ...over,
});

describe("placeForToday", () => {
  it("uses the birthplace when no home is saved", () => {
    expect(placeForToday(birth, [])).toEqual({ name: birth.place_name, lat: 18.52, lng: 73.86, timezone: "Asia/Kolkata", isBirthplace: true });
  });

  it("uses the newest saved home", () => {
    const older = home({ placeName: "Dubai, UAE", lat: 25.2, lng: 55.27, timezone: "Asia/Dubai", createdAt: "2025-01-01T00:00:00Z" });
    expect(placeForToday(birth, [older, home()])).toMatchObject({ name: "Toronto, Ontario, Canada", timezone: "America/Toronto", isBirthplace: false });
  });

  it("skips a home with a broken zone rather than dating today wrong", () => {
    expect(placeForToday(birth, [home({ timezone: "Mars/Olympus" })]).isBirthplace).toBe(true);
  });

  it("falls back to UTC when an old profile has no zone", () => {
    expect(placeForToday({ ...birth, timezone: null }, []).timezone).toBe("UTC");
  });
});

describe("describeHome", () => {
  it("is empty with no home, so the prompt is unchanged", () => {
    expect(describeHome(birth.place_name, [])).toBe("");
  });

  it("names the home, the year, the place before and the birthplace", () => {
    const text = describeHome(birth.place_name, [home(), home({ placeName: "Dubai, UAE", sinceYear: 2016, createdAt: "2024-01-01T00:00:00Z" })]);
    expect(text).toContain("WHERE THEY LIVE: Toronto, Ontario, Canada since 2021.");
    expect(text).toContain("Before that: Dubai, UAE (from 2016).");
    expect(text).toContain("Born in Pune, Maharashtra, India.");
    expect(text).toContain("never recast it");
  });

  it("does not call it a move when they live where they were born", () => {
    const text = describeHome(birth.place_name, [home({ placeName: "Pune, Maharashtra, India", sinceYear: null })]);
    expect(text).not.toContain("Born in");
    expect(text).not.toContain("A move can bear");
  });
});

describe("parseResidenceInput", () => {
  const now = new Date("2026-12-21T00:00:00Z");
  const ok = { place_name: " Toronto, Ontario, Canada ", lat: "43.65", lng: "-79.38", timezone: "America/Toronto" };

  it("accepts a city with no year", () => {
    expect(parseResidenceInput(ok, now)).toEqual({
      ok: true,
      value: { placeName: "Toronto, Ontario, Canada", lat: 43.65, lng: -79.38, timezone: "America/Toronto", sinceYear: null },
    });
  });

  it("accepts a past year and refuses a future one", () => {
    expect(parseResidenceInput({ ...ok, since_year: "2021" }, now)).toMatchObject({ ok: true, value: { sinceYear: 2021 } });
    expect(parseResidenceInput({ ...ok, since_year: "2031" }, now).ok).toBe(false);
  });

  it("refuses a missing place, bad coordinates or a made-up zone", () => {
    expect(parseResidenceInput({ ...ok, place_name: "" }, now).ok).toBe(false);
    expect(parseResidenceInput({ ...ok, lat: "abc" }, now).ok).toBe(false);
    expect(parseResidenceInput({ ...ok, lng: "200" }, now).ok).toBe(false);
    expect(parseResidenceInput({ ...ok, timezone: "Nowhere/Land" }, now).ok).toBe(false);
  });
});
