import { DateTime } from "luxon";
import { beforeAll, beforeEach, describe, expect, it, vi } from "vitest";
import { computeChart } from "@/lib/astrology/chart";
import { splitCharts, type ChartBlock } from "./chartBlock";
import { periodsOf, pratyantars, readLookup, runLookup, type LookupContext, type LookupInput, type Subject } from "./run";
import { LOOKUP_TOOL, TOPICS } from "./tool";

const sky = vi.hoisted(() => ({ fail: false, calls: 0 }));
vi.mock("@/lib/astrology/transits", async (orig) => {
  const real = await orig<typeof import("@/lib/astrology/transits")>();
  return {
    ...real,
    transitChart: async (a: Parameters<typeof real.transitChart>[0]) => {
      sky.calls++;
      if (sky.fail) throw new Error("down");
      return real.transitChart(a);
    },
  };
});

const BIRTH = { birthDate: "1999-03-14", birthTime: "06:30", lat: 23.02, lng: 72.57, timezone: "Asia/Kolkata" };
let self: Subject, other: Subject, timeless: Subject;
beforeAll(async () => {
  const make = async (name: string, b: typeof BIRTH & { timeKnown?: boolean }): Promise<Subject> => ({ name, chart: await computeChart(b, "vedic"), birthDate: b.birthDate, birthTime: `${b.birthTime}:00`, timezone: b.timezone, place: { name: "Ahmedabad", lat: b.lat, lng: b.lng } });
  self = await make("Asha", BIRTH);
  other = await make("Kabir", { ...BIRTH, birthDate: "1994-01-09", birthTime: "11:20" });
  timeless = await make("Ravi", { ...BIRTH, birthTime: "12:00", timeKnown: false });
});
const find = vi.fn(async () => [{ name: "Surat, Gujarat, India", lat: 21.17, lng: 72.83, timezone: "Asia/Kolkata", country: "India" }]);
const readings = vi.fn<LookupContext["readings"]>(async () => []);
const run = (input: Partial<LookupInput>, ctx: Partial<LookupContext> = {}) =>
  runLookup(
    { topics: ["D9"], whose: "self", draw: false, activity: "general", from: null, to: null, place: null, badFrom: null, ...input },
    { self, other: null, today: "2026-11-25", find, skyPlace: { lat: 23.02, lng: 72.57, tradition: "vedic" }, readings, ...ctx },
  );

describe("readLookup", () => {
  it("takes what the tool sends and drops what it should not", () => {
    expect(readLookup({ topics: ["D9", "D9", "nope"], whose: "x", draw: "yes", activity: "party", from: "soon", to: "2026-13-40", place: " " })).toEqual({ topics: ["D9"], whose: "self", draw: false, activity: "general", from: null, to: null, place: null, badFrom: null });
    expect(readLookup({ topics: [] })).toBeNull();
    expect(readLookup(null)).toBeNull();
  });
  it("takes a day, with a date or with none, and keeps a date that does not exist apart from today", () => {
    const day = { topics: ["day"], whose: "self", draw: false, activity: null, to: null, place: null };
    expect(readLookup({ ...day, from: "2026-12-18" })).toMatchObject({ topics: ["day"], from: "2026-12-18", badFrom: null });
    expect(readLookup({ ...day, from: null })).toMatchObject({ topics: ["day"], from: null, badFrom: null });
    expect(readLookup({ ...day, from: "2026-11-31" })).toMatchObject({ topics: ["day"], from: null, badFrom: "2026-11-31" });
    // Muhurat is handed exactly what it was before: a bad from is null.
    expect(readLookup({ ...day, topics: ["muhurat"], from: "2026-11-31" })).toMatchObject({ from: null, badFrom: null });
    expect(readLookup({ ...day, topics: ["day", "muhurat"], from: "2026-11-31" })).toMatchObject({ from: null, badFrom: "2026-11-31" });
    // One trimmed value decides both, for muhurat as for day.
    expect(readLookup({ ...day, topics: ["muhurat"], from: " 2026-12-18 ", to: "2026-12-19\n" })).toMatchObject({ from: "2026-12-18", to: "2026-12-19", badFrom: null });
  });
  it("is the same bytes every time, with no date in it", async () => {
    vi.resetModules();
    const again = (await import("./tool")).LOOKUP_TOOL;
    expect(JSON.stringify(again)).toBe(JSON.stringify(LOOKUP_TOOL));
    expect(JSON.stringify(LOOKUP_TOOL)).not.toMatch(/\d{4}-\d{2}-\d{2}|20\d\d/);
    expect(TOPICS).toContain("day");
  });
  it("is asked for everything the schema requires", () => {
    const schema = LOOKUP_TOOL.input_schema as unknown as { properties: object; required: string[] };
    expect(schema.required.sort()).toEqual(Object.keys(schema.properties).sort());
  });
});

describe("runLookup", () => {
  it("answers every topic, and draws only when asked", { timeout: 30_000 }, async () => {
    for (const topic of TOPICS) {
      const plain = await run({ topics: [topic] });
      expect(plain.error).toBeUndefined();
      expect(plain.blocks).toEqual([]);
      expect(plain.content.length).toBeGreaterThan(60);
      const drawn = await run({ topics: [topic], draw: true });
      const drawable = topic !== "sade_sati" && topic !== "muhurat" && topic !== "day";
      expect(drawn.blocks).toHaveLength(drawable ? 1 : 0);
      if (drawable) expect(splitCharts(drawn.blocks[0])).toHaveLength(1);
    }
  });
  it("draws what it describes", async () => {
    const { content, blocks } = await run({ topics: ["D9"], draw: true });
    const chart = splitCharts(blocks[0])[0] as Extract<ChartBlock, { kind: "chart" }>;
    expect(content).toContain(`Ascendant ${chart.houses[0].sign}`);
    expect(chart.houses.flatMap((h) => h.items)).toHaveLength(9);
    for (const h of chart.houses) for (const item of h.items) expect(content).toContain(`- ${item.replace(" (R)", "")}: ${h.sign}, D9 house ${h.house}`);
  });
  it("draws the birth chart as it is stored", async () => {
    const chart = splitCharts((await run({ topics: ["D1"], draw: true })).blocks[0])[0] as Extract<ChartBlock, { kind: "chart" }>;
    for (const p of self.chart.planets) expect(chart.houses[p.house - 1].items.map((x) => x.replace(" (R)", ""))).toContain(p.name);
  });
  it("gives every main period, and the finer ones running now", async () => {
    const { content } = await run({ topics: ["dasha"] });
    expect(content).toContain("(running now)");
    expect(content).toContain("PRATYANTAR");
    expect(content.match(/^- (Sun|Moon|Mars|Mercury|Jupiter|Venus|Saturn|Rahu|Ketu): /gm)!.length).toBeGreaterThanOrEqual(8);
  });
  it("has a second person only when they are in the conversation", async () => {
    expect((await run({ whose: "other" })).error).toBe(true);
    const both = await run({ whose: "both", draw: true }, { other });
    expect(both.content).toContain("Asha's D9");
    expect(both.content).toContain("Kabir's D9");
    expect(both.blocks).toHaveLength(2);
  });
  it("without a birth time reads no houses, warns about dates, and draws from the Moon", async () => {
    expect((await run({ topics: ["D9", "ashtakavarga"], draw: true }, { self: timeless })).blocks).toEqual([]);
    expect((await run({ topics: ["D9"] }, { self: timeless })).content).toContain("needs an exact birth time");
    expect((await run({ topics: ["dasha"] }, { self: timeless })).content).toContain("approximate");
    const moon = splitCharts((await run({ topics: ["D1"], draw: true }, { self: timeless })).blocks[0])[0] as Extract<ChartBlock, { kind: "chart" }>;
    expect(moon.id).toBe("Moon");
    expect(moon.houses[0].items).toContain("Moon");
  });
  it("finds a muhurat where they said, or at the birthplace and says so", async () => {
    expect((await run({ topics: ["muhurat"], activity: "vehicle", place: "Surat" })).content).toContain("Surat, Gujarat, India");
    const home = await run({ topics: ["muhurat"], activity: "vehicle" });
    expect(home.content).toContain("Ahmedabad");
    expect(home.content).toContain("birthplace");
    find.mockRejectedValueOnce(new Error("down"));
    expect((await run({ topics: ["muhurat"], place: "Nowhere" })).content).toContain("could not be found");
  });
  it("never looks at the past or further than it may", async () => {
    const past = await run({ topics: ["muhurat"], from: "2020-01-01", to: "2020-01-02" });
    expect(past.content).toContain("2026-11-25 overall");
    expect((await run({ topics: ["muhurat"], from: "2026-12-01", to: "2028-01-01" })).content).toContain("Only 92 days");
  });
});

describe("a particular day", () => {
  const MORNING = { slot: "morning", title: "A slow start", body: "Keep the first hours for quiet work.", detail: "Moon in the 4th from your Moon." };
  const NIGHT = { slot: "night", title: "Let it rest", body: "Leave the hard talk for tomorrow.", detail: null };
  const SKY = "SKY ON THAT DAY";
  const day = (from: string | null, ctx: Partial<LookupContext> = {}, input: Partial<LookupInput> = {}) => run({ topics: ["day"], from, ...input }, ctx);
  beforeEach(() => {
    readings.mockReset().mockResolvedValue([]);
    sky.fail = false;
    sky.calls = 0;
  });
  // The path the chat takes: what the model sent, read, then run.
  const asSent = (from: unknown, today = "2026-11-25") =>
    runLookup(readLookup({ topics: ["day"], whose: "self", draw: false, activity: null, from, to: null, place: null })!, {
      self, other: null, today, find, skyPlace: { lat: 23.02, lng: 72.57, tradition: "vedic" }, readings,
    });

  it("gives back the readings they were sent, as stored, morning first", async () => {
    readings.mockResolvedValueOnce([NIGHT, MORNING]);
    const { content, error, blocks } = await day("2026-11-20");
    expect(error).toBeUndefined();
    expect(blocks).toEqual([]);
    expect(readings).toHaveBeenCalledTimes(1);
    expect(readings).toHaveBeenCalledWith("2026-11-20");
    expect(content).toContain("the reading they were sent that day");
    for (const r of [MORNING, NIGHT]) for (const v of [r.title, r.body, r.detail]) if (v) expect(content).toContain(v);
    expect(content.indexOf(MORNING.body)).toBeLessThan(content.indexOf(NIGHT.body));
    expect(content).toContain(SKY);
    expect(content).toContain("Friday, 20 November 2026");
  });
  it("says plainly when none was sent, and that what follows is computed now", async () => {
    const { content } = await day("2026-11-20");
    expect(content).toContain("No reading was sent to them that day");
    expect(content).toContain("computed now");
    expect(content).toContain(SKY);
    expect(content).toMatch(/Panchang .*tithi .*nakshatra /);
  });
  it("never says none was sent when the stored one could not be read", async () => {
    readings.mockResolvedValueOnce(null);
    const failed = (await day("2026-11-20")).content;
    readings.mockRejectedValueOnce(new Error("down"));
    const threw = (await day("2026-11-20")).content;
    for (const content of [failed, threw]) {
      expect(content).toContain("could not be read just now");
      expect(content).not.toContain("No reading was sent");
      expect(content).toContain(SKY);
    }
  });
  it("answers a coming day from the sky alone", async () => {
    const { content } = await day("2026-12-05");
    expect(readings).not.toHaveBeenCalled();
    expect(content).toContain(SKY);
    expect(content).not.toMatch(/reading (was|they were) sent/);
  });
  it("reads only their own stored readings when another person is there", async () => {
    readings.mockResolvedValueOnce([MORNING]);
    const { content } = await day("2026-11-20", { other }, { whose: "both" });
    expect(readings).toHaveBeenCalledTimes(1);
    const theirs = content.slice(content.indexOf("Kabir's day"));
    expect(content.indexOf("Kabir's day")).toBeGreaterThan(content.indexOf(MORNING.body));
    expect(theirs).toContain(SKY);
    expect(theirs).not.toContain(MORNING.body);
    expect(theirs).not.toMatch(/reading (was|they were) sent|could not be read/);
  });
  it("says how the day sits against today", async () => {
    const at = async (from: string | null, today = "2026-11-25") => (await day(from, { today })).content.split("\n")[0];
    expect(await at(null)).toContain("Wednesday, 25 November 2026 (2026-11-25), today");
    expect(await at("2026-11-24")).toMatch(/, yesterday\b/);
    expect(await at("2026-11-22")).toContain(", 3 days ago");
    expect(await at("2026-11-26")).toMatch(/, tomorrow\b/);
    expect(await at("2026-12-05")).toContain(", in 10 days");
    expect(await at("2026-11-29", "2026-12-02")).toContain(", 3 days ago");
    expect(await at("2027-01-01", "2026-12-31")).toMatch(/Friday, 1 January 2027 .*tomorrow/);
  });
  it("turns away a day it cannot look up, in one line", async () => {
    for (const from of ["1899-12-31", "2101-01-01", "2027-02-30"]) {
      const { content } = await day(from);
      expect(content.split("\n\n")[0]).toMatch(/^Asha's day .*cannot be looked up/);
      expect(content.split("\n\n")[0]).not.toContain("\n");
      expect(content).not.toContain(SKY);
    }
    expect(readings).not.toHaveBeenCalled();
  });
  it("turns back a date that does not exist, as the chat sends it, and never answers it as today", async () => {
    for (const from of ["2026-11-31", "2027-02-30", "the last day of November"]) {
      const { content } = await asSent(from);
      const first = content.split("\n\n")[0];
      expect(first).toContain(`Asha's day "${from}" cannot be looked up: the date given is not a real calendar date`);
      expect(first).toContain("Work the date out again from today's date");
      expect(first).toContain("ask them which day they mean");
      expect(content).not.toMatch(/\), today\./);
      expect(content).not.toContain("SKY ON THAT DAY");
    }
    expect(readings).not.toHaveBeenCalled();
    expect(sky.calls).toBe(0);
    expect((await asSent("1899-12-31")).content).toContain("the date given is outside 1900 to 2100");
  });
  it("reads a padded date as the date it is", async () => {
    for (const from of [" 2026-12-18", "2026-12-18 ", "\t2026-12-18\n"]) {
      readings.mockClear();
      const { content } = await asSent(from, "2026-12-20");
      expect(content.split("\n")[0]).toBe("Asha's day: Friday, 18 December 2026 (2026-12-18), 2 days ago.");
      expect(readings).toHaveBeenCalledTimes(1);
      expect(readings).toHaveBeenCalledWith("2026-12-18");
    }
  });
  it("never answers a date that was given as today", async () => {
    const today = "2026-11-25";
    for (const from of ["", "   ", "yesterday", "2026-12-20T10:00:00Z", "2026-11-31", " 2026-11-31 ", 20261218, null, " 2026-12-18 "]) {
      const first = (await asSent(from, today)).content.split("\n\n")[0];
      const asked = typeof from === "string" ? from.trim() : "";
      if (!asked) expect(first, String(from)).toContain(`(${today}), today.`);
      else if (first.includes("cannot be looked up")) expect(first, asked).toContain(`"${asked}"`);
      else expect(first, asked).toContain(`(${asked}), `);
      if (asked) expect(first, asked).not.toContain(", today.");
    }
  });
  it("knows a leap day", async () => {
    expect((await asSent("2028-02-29")).content).toContain("Tuesday, 29 February 2028 (2028-02-29)");
    expect((await asSent("2027-02-29")).content).toContain("is not a real calendar date");
  });
  it("says today's night reading is still to come, and only for today", async () => {
    readings.mockResolvedValue([MORNING]);
    expect((await day("2026-11-25")).content).toContain("The night reading for today has not been sent yet.");
    expect((await day("2026-11-24")).content).not.toContain("has not been sent yet");
    readings.mockResolvedValue([MORNING, NIGHT]);
    expect((await day("2026-11-25")).content).not.toContain("has not been sent yet");
  });
  it("asks for it to be given faithfully, in their language too", async () => {
    readings.mockResolvedValueOnce([MORNING]);
    expect((await day("2026-11-20")).content).toContain("Give it faithfully, and translate it faithfully when they write in another language");
  });
  it("prints no empty detail", async () => {
    readings.mockResolvedValueOnce([NIGHT]);
    const { content } = await day("2026-11-20");
    expect(content).toContain(`[night] ${NIGHT.title}\n${NIGHT.body}\n\n${SKY}`);
    expect(content).not.toContain("null");
  });
  it("keeps the reading that was found when the sky cannot be computed", async () => {
    readings.mockResolvedValueOnce([MORNING]);
    sky.fail = true;
    const { content, error } = await day("2026-11-20");
    expect(error).toBeUndefined();
    expect(content).toContain(MORNING.body);
    expect(content).toContain("That day's sky could not be computed just now");
    expect(content).not.toContain(SKY);
  });
  it("for the other person alone gives the sky only", async () => {
    const { content } = await day("2026-11-20", { other }, { whose: "other" });
    expect(readings).not.toHaveBeenCalled();
    expect(content).toContain("Kabir's day: Friday, 20 November 2026");
    expect(content).toContain(SKY);
    expect(content).not.toContain("Asha's");
    expect(content).not.toMatch(/reading (was|they were) sent|could not be read/);
  });
  it("without a birth time counts no houses from the ascendant", async () => {
    const { content } = await day("2026-11-20", { self: timeless });
    expect(content).toContain(SKY);
    expect(content).toContain("from the Moon");
    expect(content).not.toContain("from the ascendant");
  });
});

it("splits a sub-period into nine that fill it", () => {
  const p = pratyantars({ lord: "Saturn", start: "2026-01-01", end: "2028-01-01" });
  expect(p).toHaveLength(9);
  expect(p[0]).toMatch(/^Saturn 2026-01-01/);
  expect(p[8]).toMatch(/2028-01-01$/);
});

it("agrees to the day with the dasha stored on the chart", { timeout: 30_000 }, async () => {
  for (let i = 0; i < 40; i++) {
    const b = { ...BIRTH, birthDate: DateTime.fromISO("1970-01-03").plus({ days: i * 391 }).toISODate()!, birthTime: `${String((i * 7) % 24).padStart(2, "0")}:${String((i * 13) % 60).padStart(2, "0")}` };
    const chart = await computeChart(b, "vedic");
    const periods = periodsOf(chart, DateTime.fromISO(`${b.birthDate}T${b.birthTime}`, { zone: b.timezone }).toUTC())!;
    const d = chart.dasha!;
    const maha = periods.find((p) => p.lord === d.mahadasha && p.start === d.mahadashaStart && p.end === d.mahadashaEnd);
    expect(maha?.antardashas.find((a) => a.lord === d.antardasha)).toMatchObject({ start: d.antardashaStart, end: d.antardashaEnd });
  }
});
