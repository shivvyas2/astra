import { describe, it, expect } from "vitest";
import { dateOrder, displayZone, parseRegion, parseZone, regionFromHeaders } from "./region";

describe("parseRegion", () => {
  it("keeps a two-letter country code", () => {
    expect(parseRegion("IN")).toBe("IN");
    expect(parseRegion("US")).toBe("US");
    expect(parseRegion("GB")).toBe("GB");
  });

  it("rejects anything else", () => {
    for (const bad of ["in", "USA", "", " US", "US ", "U S", "<b>", "I1", null, undefined]) {
      expect(parseRegion(bad), String(bad)).toBeNull();
    }
  });
});

describe("parseZone", () => {
  it("keeps a zone Intl knows", () => {
    expect(parseZone("Asia/Kolkata")).toBe("Asia/Kolkata");
    expect(parseZone("America/New_York")).toBe("America/New_York");
  });

  it("rejects a zone Intl does not know", () => {
    for (const bad of ["Mars/Olympus_Mons", "not a zone", "<script>", "", null, undefined]) {
      expect(parseZone(bad), String(bad)).toBeNull();
    }
  });
});

describe("regionFromHeaders", () => {
  it("reads Vercel's country and zone, validated", () => {
    const h = new Headers({ "x-vercel-ip-country": "US", "x-vercel-ip-timezone": "America/Chicago" });
    expect(regionFromHeaders(h)).toEqual({ region: "US", zone: "America/Chicago" });
    expect(regionFromHeaders(new Headers({ "x-vercel-ip-country": "usa", "x-vercel-ip-timezone": "Nowhere/Here" }))).toEqual({ region: null, zone: null });
    expect(regionFromHeaders(new Headers())).toEqual({ region: null, zone: null });
  });
});

describe("dateOrder", () => {
  it("is month first where the region's English puts the month first", () => {
    expect(dateOrder("US")).toBe("month");
  });

  it("is day first elsewhere, and when the region is unknown", () => {
    expect(dateOrder("IN")).toBe("day");
    expect(dateOrder("GB")).toBe("day");
    expect(dateOrder(null)).toBe("day");
    expect(dateOrder(undefined)).toBe("day");
  });
});

describe("displayZone", () => {
  it("takes the request's zone, then the profile's, then UTC", () => {
    expect(displayZone("America/Chicago", "Asia/Kolkata")).toBe("America/Chicago");
    expect(displayZone(null, "Asia/Kolkata")).toBe("Asia/Kolkata");
    expect(displayZone(null, "Bad/Zone")).toBe("UTC");
    expect(displayZone(null, null)).toBe("UTC");
  });

  it("puts an instant on the day it was where the reader is", () => {
    // 20:30 UTC on 18 December is already the 19th in India and still the 18th in Chicago.
    const at = "2026-12-18T20:30:00Z";
    const day = (zone: string) => new Date(at).toLocaleDateString("en-US", { month: "long", day: "numeric", timeZone: zone });
    expect(day(displayZone("America/Chicago", "Asia/Kolkata"))).toBe("December 18");
    expect(day(displayZone(null, "Asia/Kolkata"))).toBe("December 19");
    expect(day(displayZone(null, null))).toBe("December 18");
  });
});
