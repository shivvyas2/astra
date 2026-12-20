import { describe, it, expect } from "vitest";
import { createI18n } from "./core";
import { messagesFor } from "./dictionaries";
import { clockTime, longDate, shortDate } from "./astro";
import { prettyDate, shortDate as pdfShortDate } from "@/lib/pdf/kundli";
import { windowLabel } from "@/lib/memory/types";
import { intlLocale } from "./config";

/** The places that used to name a fixed English locale now follow the reader's region. */

const en = (region?: string | null) => createI18n("en", messagesFor("en"), undefined, region);

describe("dates that had a fixed locale", () => {
  it("compare-dates' long date", () => {
    expect(longDate(en("IN"), "2026-12-18")).toBe("Fri, 18 December 2026");
    expect(longDate(en("US"), "2026-12-18")).toBe("Fri, December 18, 2026");
    // As before without a region.
    expect(longDate(en(), "2026-12-18")).toBe("Fri, 18 December 2026");
  });

  it("the engine-style short date", () => {
    expect(shortDate(en("IN"), "2027-03-12")).toBe("12 Mar 2027");
    expect(shortDate(en("US"), "2027-03-12")).toBe("Mar 12, 2027");
    expect(shortDate(en(), "2027-03-12")).toBe("12 Mar 2027");
  });

  it("the kundli PDF", () => {
    expect(prettyDate("1994-09-12", "IN")).toBe("12 September 1994");
    expect(prettyDate("1994-09-12", "US")).toBe("September 12, 1994");
    expect(prettyDate("1994-09-12")).toBe("12 September 1994");
    expect(pdfShortDate("2032-04-01", "US")).toBe("Apr 2032");
  });

  it("a match card's birth time", () => {
    expect(clockTime(en("US"), "06:30")).toBe("6:30 AM");
    expect(clockTime(en("IN"), "18:05")).toMatch(/^6:05\spm$/i);
    expect(clockTime(en(), "18:05")).toBe("6:05 PM");
    expect(clockTime(en("US"), "bad")).toBe("");
  });

  it("a prediction's window", () => {
    expect(windowLabel("2027-03-01", "2027-06-30", intlLocale("en", "IN"))).toBe("Mar–Jun 2027");
    expect(windowLabel("2027-03-01", "2027-06-30", intlLocale("en", "US"))).toBe("Mar–Jun 2027");
  });
});
