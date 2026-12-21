import { describe, it, expect } from "vitest";
import { createI18n } from "./core";
import { messagesFor } from "./dictionaries";
import { clockTime, engineText, longDate, shortDate, timingText } from "./astro";
import { personalTiming, type TimingEvent } from "@/lib/timing/engine";
import type { SkyEvent } from "@/lib/timing/sky";
import type { Chart } from "@/lib/astrology/types";
import { timingIcs } from "@/lib/timing/ics";
import { icsWordsFor } from "@/lib/timing/icsWords";
import { engineDate } from "@/lib/timing/engineDate";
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

describe("a country Intl has no English for (CN, BR, KR) is day first at every kind of site", () => {
  for (const region of ["CN", "BR", "KR"]) {
    it(region, () => {
      const i = en(region);
      // i18n.date with its default fallback (Today, Plus, IntakeForm, PanchangView).
      expect(i.date("2026-12-18T12:00:00Z", { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" })).toBe("18 December 2026");
      expect(shortDate(i, "2027-03-12")).toBe("12 Mar 2027");
      expect(longDate(i, "2026-12-18")).toBe("Fri, 18 December 2026");
      expect(prettyDate("1994-09-12", region)).toBe("12 September 1994");
      expect(clockTime(i, "18:05")).toMatch(/^6:05\spm$/i);
    });
  }
});

// Invented chart: Moon and Mars in Leo, so an ingress there passes over two planets.
const natal = {
  tradition: "vedic",
  ascendant: { sign: "Pisces", degree: 10 },
  houses: [],
  moonSign: "Leo",
  sunSign: "Pisces",
  planets: [
    { name: "Moon", sign: "Leo", degree: 12, house: 6, retrograde: false },
    { name: "Mars", sign: "Leo", degree: 20, house: 6, retrograde: false },
    { name: "Venus", sign: "Aries", degree: 3, house: 2, retrograde: false },
  ],
} as unknown as Chart;
const sky: SkyEvent[] = [
  { kind: "ingress", date: "2026-10-31", body: "Jupiter", sign: "Leo", from: "Cancer", retrograde: false },
  { kind: "ingress", date: "2027-03-12", body: "Jupiter", sign: "Cancer", from: "Leo", retrograde: true },
];
const periods = [{ lord: "Venus", start: "2020-01-01", end: "2040-01-01", antardashas: [{ lord: "Mars", start: "2027-03-12", end: "2028-01-04" }] }];
const events = personalTiming({ natal, sky, periods: periods as never, today: "2026-10-09", horizonEnd: "2027-10-09" });
const byId = (id: string) => events.find((e) => e.id === id) as TimingEvent;

describe("key dates follow the reader's region in English", () => {
  const jupiter = byId("2026-10-31-Jupiter-ingress");
  const dasha = byId("2027-03-12-Mars-dasha");

  it("the engine wrote what these tests read", () => {
    expect(jupiter.detail).toBe("Jupiter moves from Cancer into Leo. It passes over your natal Moon and Mars. Until 12 Mar 2027.");
    expect(dasha.detail).toBe("Your Venus–Mars period runs 12 Mar 2027 to 4 Jan 2028. Mars is natally in your 6th house.");
  });

  it("month first in the United States, with the engine's words", () => {
    expect(timingText(en("US"), jupiter).detail).toBe("Jupiter moves from Cancer into Leo. It passes over your natal Moon and Mars. Until Mar 12, 2027.");
    expect(timingText(en("US"), dasha).detail).toBe("Your Venus–Mars period runs Mar 12, 2027 to Jan 4, 2028. Mars is natally in your 6th house.");
  });

  it("day first in India", () => {
    expect(timingText(en("IN"), dasha).detail).toBe("Your Venus–Mars period runs 12 Mar 2027 to 4 Jan 2028. Mars is natally in your 6th house.");
    expect(timingText(en("IN"), jupiter).detail).toContain("Moon and Mars. Until 12 Mar 2027.");
  });

  it("exactly the engine's text when the region is unknown", () => {
    for (const e of events) {
      expect(timingText(en(), e)).toEqual({ title: e.title, detail: e.detail });
      expect(engineText(null, e)).toEqual({ title: e.title, detail: e.detail });
    }
  });

  it("the calendar file, with the .ics route's own words", () => {
    const stamp = new Date("2026-12-18T00:00:00Z");
    const unfold = (text: string) => text.replace(/\r\n /g, "");
    const us = unfold(timingIcs(events, stamp, icsWordsFor(en("US"))));
    expect(us).toContain("Until Mar 12\\, 2027.");
    expect(us).toContain("Window closes Jan 4\\, 2028.");
    // No region: exactly the file the engine's English always made.
    expect(icsWordsFor(en())).toBeUndefined();
    expect(timingIcs(events, stamp, icsWordsFor(en()))).toBe(timingIcs(events, stamp));
  });
});

describe("engineText rewrites each of the event's dates whole, once", () => {
  const formats = new Map<string, Intl.DateTimeFormat>();
  const fmt = (tag: string | null) => (iso: string) => {
    if (!tag) return engineDate(iso);
    if (!formats.has(tag)) formats.set(tag, new Intl.DateTimeFormat(tag, { day: "numeric", month: "short", year: "numeric", timeZone: "UTC" }));
    return formats.get(tag)!.format(new Date(`${iso}T12:00:00Z`));
  };
  const event = (date: string, end: string | null, detail: (d: (iso: string) => string) => string, title = "Mars sub-period begins (Venus major period)"): TimingEvent =>
    ({ id: `${date}-x`, date, end, kind: "dasha", body: "Mars", title, detail: detail(engineDate), topics: [], tone: "mixed", houseFromAsc: null, houseFromMoon: null, facts: null }) as unknown as TimingEvent;
  const regions: [string, string | null][] = [["US", "en-US"], ["IN", "en-IN"], ["none", null]];
  const check = (date: string, end: string | null, detail: (d: (iso: string) => string) => string) => {
    for (const [name, tag] of regions) {
      const out = engineText(tag, event(date, end, detail));
      expect(out.detail, `${name} ${date} ${end}`).toBe(detail(fmt(tag)));
    }
  };
  const runs = (a: string, b: string) => (d: (iso: string) => string) => `Your Venus–Mars period runs ${d(a)} to ${d(b)}. Mars is natally in your 6th house.`;
  const until = (b: string) => (d: (iso: string) => string) => `Jupiter moves from Cancer into Leo. Until ${d(b)}.`;

  it("a start on the 1st and an end on the 21st, 11th or 31st", () => {
    for (const end of ["2027-03-21", "2027-03-11", "2027-03-31"]) {
      check("2027-03-01", end, runs("2027-03-01", end));
      // Only the end in the text, the start's date a substring of it.
      check("2027-03-01", end, until(end));
    }
    expect(engineText("en-US", event("2027-03-01", "2027-03-21", until("2027-03-21"))).detail).toBe("Jupiter moves from Cancer into Leo. Until Mar 21, 2027.");
  });

  it("a start on the 2nd and an end on the 12th or 22nd", () => {
    for (const end of ["2027-03-12", "2027-03-22"]) {
      check("2027-03-02", end, runs("2027-03-02", end));
      check("2027-03-02", end, until(end));
    }
  });

  it("a start and end on the same day", () => {
    check("2027-03-05", "2027-03-05", runs("2027-03-05", "2027-03-05"));
  });

  it("dates at the very start and the very end of the text", () => {
    check("2027-03-01", "2027-03-31", (d) => `${d("2027-03-01")} to ${d("2027-03-31")}`);
  });

  it("an event whose end is null", () => {
    check("2027-03-01", null, (d) => `${d("2027-03-01")}: Mars turns direct; not 21 Mar 2027.`);
  });

  // 784 pairs: fast on its own, slow only when the machine is busy, so this one test gets 20 seconds.
  it("every pair of days in one month (US): both regional dates, no engine date left", () => {
    for (let a = 1; a <= 28; a++) {
      for (let b = 1; b <= 28; b++) {
        const start = `2027-03-${String(a).padStart(2, "0")}`;
        const end = `2027-03-${String(b).padStart(2, "0")}`;
        const out = engineText("en-US", event(start, end, runs(start, end))).detail;
        expect(out).toBe(runs(start, end)(fmt("en-US")));
        expect(out).toContain(`Mar ${a}, 2027`);
        expect(out).toContain(`Mar ${b}, 2027`);
        expect(out).not.toMatch(/\b\d{1,2} Mar 2027\b/);
      }
    }
  }, 20_000);
});
