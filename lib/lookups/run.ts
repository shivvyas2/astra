import { DateTime } from "luxon";
import { ashtakavarga, describeAshtakavarga } from "@/lib/astrology/ashtakavarga";
import { signIndex, SIGNS } from "@/lib/astrology/constants";
import { vimshottariTimeline, type DashaPeriod } from "@/lib/astrology/dasha";
import { describeSadeSati, moonIsCertain } from "@/lib/astrology/saturn";
import { describeGochara, transitChart } from "@/lib/astrology/transits";
import type { Chart, Tradition } from "@/lib/astrology/types";
import { describeVarga, vargaChart, VARGAS, type Varga } from "@/lib/astrology/vargas";
import { ACTIVITIES, describeMuhurat, MAX_DAYS, natalStars, type Activity } from "@/lib/panchang/muhurat";
import { openSky, panchangDay } from "@/lib/panchang/panchang";
import { moonLongitudeFrom } from "@/lib/timeline/build";
import type { GeoResult } from "@/lib/geo";
import { writeChart, writeDasha, type DrawnHouse } from "./chartBlock";
import { TOPICS, type LookupTopic } from "./tool";

/** Someone whose chart is in the conversation. */
export type Subject = { name: string; chart: Chart; birthDate: string; birthTime: string; timezone: string; place: { name: string; lat: number; lng: number } };
export type LookupResult = { content: string; error?: boolean; /** Charts to draw, in order, for the reply's head. */ blocks: string[] };

/** A daily reading as it was sent to them. */
export type StoredReading = { slot: string; title: string; body: string; detail: string | null };

export type LookupContext = {
  self: Subject;
  other: Subject | null;
  /** Their local date, YYYY-MM-DD. */
  today: string;
  find: (place: string) => Promise<GeoResult[]>;
  /** Where the chat computes today's sky, so another day's matches it. */
  skyPlace: { lat: number; lng: number; tradition: Tradition };
  /** Their own readings sent on a date. Null when the read failed. */
  readings: (date: string) => Promise<StoredReading[] | null>;
  /**
   * Where they live now (lib/profiles/residence.ts placeForToday): local
   * times like muhurat and panchang are for here. Absent, the birthplace.
   */
  home?: { name: string; lat: number; lng: number; timezone: string; isBirthplace: boolean };
};

/** The place local times are read for, and how to name it to them. */
function homeOf(ctx: LookupContext): { place: { name: string; lat: number; lng: number; timezone: string }; called: string } {
  if (ctx.home && !ctx.home.isBirthplace) {
    const { name, lat, lng, timezone } = ctx.home;
    return { place: { name, lat, lng, timezone }, called: `where they live (${name})` };
  }
  return { place: { ...ctx.self.place, timezone: ctx.self.timezone }, called: "their birthplace" };
}

export type LookupInput = { topics: LookupTopic[]; whose: "self" | "other" | "both"; draw: boolean; activity: Activity; from: string | null; to: string | null; place: string | null; /** For day: a from that was given but is not a real date, as given. */ badFrom: string | null };

const DATE = /^\d{4}-\d{2}-\d{2}$/;
const isDate = (v: unknown): v is string => typeof v === "string" && DATE.test(v) && DateTime.fromISO(v).isValid;
/** A string, trimmed; anything else, or a blank string, was not given. */
const given = (v: unknown): string | null => (typeof v === "string" && v.trim() ? v.trim() : null);

/** Null when it did not arrive in the right shape. */
export function readLookup(input: unknown): LookupInput | null {
  const o = (input ?? {}) as Record<string, unknown>;
  const topics = Array.isArray(o.topics) ? [...new Set(o.topics)].filter((t): t is LookupTopic => (TOPICS as readonly unknown[]).includes(t)) : [];
  if (!topics.length) return null;
  // Null from is today. Both fields come from one trimmed value, so they can
  // never disagree: a real date is from, and a day asked for that does not
  // exist (2026-11-31) is badFrom, turned back rather than answered as today,
  // whose stored reading would then pass for that day's. Muhurat sees null.
  const from = given(o.from);
  const real = from !== null && isDate(from as unknown);
  const to = given(o.to);
  return {
    topics: topics.slice(0, 6),
    whose: o.whose === "other" || o.whose === "both" ? o.whose : "self",
    draw: o.draw === true,
    activity: (ACTIVITIES as readonly unknown[]).includes(o.activity) ? (o.activity as Activity) : "general",
    from: real ? from : null,
    to: to !== null && isDate(to) ? to : null,
    place: typeof o.place === "string" && o.place.trim() ? o.place.trim().slice(0, 120) : null,
    badFrom: topics.includes("day") && from !== null && !real ? from.slice(0, 40) : null,
  };
}

const MAX_BLOCKS = 3;

export async function runLookup(input: LookupInput, ctx: LookupContext): Promise<LookupResult> {
  if (input.whose !== "self" && !ctx.other) {
    return { content: "There is no second person's chart in this conversation. Use propose_match or use_saved_person first.", error: true, blocks: [] };
  }
  const people = [...(input.whose !== "other" ? [ctx.self] : []), ...(input.whose !== "self" ? [ctx.other!] : [])];
  const out: string[] = [];
  const blocks: string[] = [];

  for (const who of people) {
    for (const topic of input.topics) {
      if (topic === "muhurat") continue;
      const { text, block } = await one(topic, who, ctx, input, who === people[0]);
      out.push(`${who.name}'s ${text}`);
      if (input.draw && block && blocks.length < MAX_BLOCKS) blocks.push(block);
    }
  }
  if (input.topics.includes("muhurat")) out.push(await muhurat(input, ctx));
  if (input.draw) {
    out.push(
      blocks.length
        ? `Drawn on their screen, above your words: ${blocks.map((b) => b.slice(2, b.indexOf("**", 2))).join("; ")}.`
        : "Nothing could be drawn for this. Say so in a few words.",
    );
  }
  out.push("Answer their question now from this and the chart, in the language and script of their newest message (Hindi or Gujarati in English letters is answered the same way).");
  return { content: out.join("\n\n"), blocks };
}

const NEEDS_TIME = "needs an exact birth time, which is not known. Say so in one sentence and suggest adding it in the profile; read what the signs do show.";

async function one(topic: LookupTopic, who: Subject, ctx: LookupContext, input: LookupInput, first: boolean): Promise<{ text: string; block?: string }> {
  const { chart, name } = who;
  const { today } = ctx;
  if ((VARGAS as readonly string[]).includes(topic)) {
    const v = vargaChart(chart, topic as Varga);
    if (!v) return { text: `${topic} ${NEEDS_TIME}` };
    return { text: describeVarga(v), block: writeChart(v.varga, name, houses(v.ascendant, v.planets)) };
  }
  if (topic === "D1") {
    // Without a birth time it is drawn from the Moon, as the Kundli page does.
    const known = chart.timeKnown !== false;
    const block = writeChart(known ? "D1" : "Moon", name, houses(known ? chart.ascendant.sign : chart.moonSign, chart.planets));
    return { text: known ? "birth chart is the one in your instructions." : "birth time is unknown, so the chart is drawn with the Moon's sign first. Say so once.", block };
  }
  if (topic === "ashtakavarga") {
    const av = ashtakavarga(chart);
    if (!av) return { text: `ashtakavarga ${NEEDS_TIME}` };
    const asc = signIndex(av.ascendant);
    const rows = Array.from({ length: 12 }, (_, i): DrawnHouse => ({ house: i + 1, sign: SIGNS[(asc + i) % 12], items: [String(av.sarva[(asc + i) % 12])] }));
    return { text: describeAshtakavarga(av), block: writeChart("SAV", name, rows) };
  }
  if (topic === "dasha") return dasha(who, today);
  if (topic === "day") return { text: await day(who, input.badFrom ?? input.from ?? today, ctx, first) };
  return { text: await describeSadeSati({ moonSign: chart.moonSign, birthDate: who.birthDate, today, moonCertain: moonIsCertain(chart) }) };
}

function houses(ascendant: string, planets: { name: string; sign: string; retrograde: boolean }[]): DrawnHouse[] {
  const asc = signIndex(ascendant);
  return Array.from({ length: 12 }, (_, i) => {
    const sign = SIGNS[(asc + i) % 12];
    return {
      house: i + 1,
      sign,
      items: planets.filter((p) => p.sign === sign).map((p) => (p.retrograde && p.name !== "Rahu" && p.name !== "Ketu" ? `${p.name} (R)` : p.name)),
    };
  });
}

/**
 * Every period, agreeing to the day with the dasha stored on the chart. The
 * Moon is stored to a hundredth of a degree, which is up to three days of
 * dasha, so the thousandths that give the stored dates back are found first.
 */
export function periodsOf(chart: Chart, birth: DateTime): DashaPeriod[] | null {
  const moon = moonLongitudeFrom(chart);
  if (moon === null) return null;
  const want = chart.dasha;
  const plain = vimshottariTimeline(moon, birth);
  if (!want) return plain;
  for (let k = 0; k <= 60; k++) {
    for (const sign of k ? [1, -1] : [1]) {
      const tried = vimshottariTimeline(moon + sign * k * 0.0001, birth);
      const p = tried.find((x) => x.lord === want.mahadasha && x.start === want.mahadashaStart && x.end === want.mahadashaEnd);
      if (p?.antardashas.some((a) => a.lord === want.antardasha && a.start === want.antardashaStart && a.end === want.antardashaEnd)) return tried;
    }
  }
  return plain;
}

/** A hundred years of life is what anyone asks about. */
const YEARS = 100;

function dasha(who: Subject, today: string): { text: string; block?: string } {
  const birth = DateTime.fromISO(`${who.birthDate}T${who.birthTime.slice(0, 5)}`, { zone: who.timezone }).toUTC();
  const all = birth.isValid ? periodsOf(who.chart, birth) : null;
  if (!all) return { text: "dasha dates could not be computed." };
  const periods = all.filter((p) => p.start < birth.plus({ years: YEARS }).toISODate()!);
  const at = periods.findIndex((p) => p.start <= today && today < p.end);
  const lines = [`VIMSHOTTARI DASHA, every main period (a main period's sub-periods follow it):`];
  if (who.chart.timeKnown === false) lines.push("The birth time is unknown, so every date here is approximate and can be off by months or more. Say so once.");
  const subs = (p: DashaPeriod) => p.antardashas.map((a) => `${a.lord} ${a.start} to ${a.end}${a.start <= today && today < a.end ? " (now)" : ""}`).join("; ");
  periods.forEach((p, i) => {
    lines.push(`- ${p.lord}: ${p.start} to ${p.end}${i === at ? " (running now)" : p.end <= today ? " (over)" : ""}. ${subs(p)}`);
  });
  const now = periods[at]?.antardashas.find((a) => a.start <= today && today < a.end);
  if (now) lines.push(`PRATYANTAR inside ${periods[at].lord}-${now.lord}: ${pratyantars(now).join("; ")}`);
  return { text: lines.join("\n"), block: writeDasha(who.name, periods.map((p) => ({ lord: p.lord, start: p.start, end: p.end }))) };
}

const ORDER: [string, number][] = [["Ketu", 7], ["Venus", 20], ["Sun", 6], ["Moon", 10], ["Mars", 7], ["Rahu", 18], ["Jupiter", 16], ["Saturn", 19], ["Mercury", 17]];

/** The nine sub-sub-periods of an antardasha, each its lord's share of 120. */
export function pratyantars(a: { lord: string; start: string; end: string }): string[] {
  const start = DateTime.fromISO(a.start, { zone: "utc" });
  const days = DateTime.fromISO(a.end, { zone: "utc" }).diff(start, "days").days;
  const first = ORDER.findIndex(([l]) => l === a.lord);
  let done = 0;
  return ORDER.map((_, i) => {
    const [lord, years] = ORDER[(first + i) % 9];
    const from = start.plus({ days: (days * done) / 120 });
    done += years;
    return `${lord} ${from.toISODate()} to ${start.plus({ days: (days * done) / 120 }).toISODate()}`;
  });
}

const DEFAULT_DAYS = 60;

async function muhurat(input: LookupInput, ctx: LookupContext): Promise<string> {
  const from = input.from && input.from >= ctx.today ? input.from : ctx.today;
  const start = DateTime.fromISO(from, { zone: "utc" });
  const cap = start.plus({ days: MAX_DAYS - 1 }).toISODate()!;
  const asked = input.to && input.to >= from ? input.to : input.to ? from : start.plus({ days: DEFAULT_DAYS - 1 }).toISODate()!;
  const to = asked < cap ? asked : cap;
  const home = homeOf(ctx);
  let place = home.place;
  let note = input.place ? "" : `They did not say where, so this is for ${home.called}. Say so and offer another town.`;
  if (input.place) {
    const found = (await ctx.find(input.place).catch(() => []))[0];
    if (found) place = { name: found.name, lat: found.lat, lng: found.lng, timezone: found.timezone };
    else note = `"${input.place}" could not be found, so this is for ${home.called}. Say so and ask for a nearby larger town.`;
  }
  const natals = [natalStars(ctx.self.name, ctx.self.chart)];
  if (ctx.other && (input.whose !== "self" || input.activity === "marriage")) natals.push(natalStars(ctx.other.name, ctx.other.chart));
  const text = await describeMuhurat({ activity: input.activity, from, to, place, natals });
  if (asked > cap) note += ` Only ${MAX_DAYS} days at a time can be checked; offer to look further.`;
  return note ? `${text}\n${note}` : text;
}

/** The dates a day can be asked about: what the ephemeris and a lifetime cover. */
const FIRST_DAY = "1900-01-01";
const LAST_DAY = "2100-12-31";

/**
 * What a particular day held or holds for someone: the readings they were
 * sent that day, as they were stored, then that day's sky over their chart. A past
 * day with nothing stored is answered from the sky and says so, so a reading
 * written now is never passed off as the one they received. Stored readings
 * are only ever their own: the other person in a match was never sent any.
 */
async function day(who: Subject, date: string, ctx: LookupContext, first: boolean): Promise<string> {
  const at = DateTime.fromISO(date, { zone: "utc" }).setLocale("en");
  const real = DATE.test(date) && at.isValid;
  if (!real || date < FIRST_DAY || date > LAST_DAY) {
    const why = real ? "is outside 1900 to 2100" : "is not a real calendar date";
    return `day "${date}" cannot be looked up: the date given ${why}. Work the date out again from today's date and call look_up again, or ask them which day they mean.`;
  }
  const lines = [`day: ${at.toFormat("cccc, d LLLL yyyy")} (${date}), ${relative(date, ctx.today)}.`];
  if (who === ctx.self && date <= ctx.today) lines.push(await sent(date, ctx.today, ctx));
  lines.push(await skyOn(who, date, ctx));
  if (first) {
    const line = await panchangLine(date, ctx);
    if (line) lines.push(line);
  }
  return lines.join("\n\n");
}

/** From the two date strings, so the server's own clock never decides "yesterday". */
function relative(date: string, today: string): string {
  const n = Math.round(DateTime.fromISO(date, { zone: "utc" }).diff(DateTime.fromISO(today, { zone: "utc" }), "days").days);
  if (n === 0) return "today";
  if (n === -1) return "yesterday";
  if (n === 1) return "tomorrow";
  return n < 0 ? `${-n} days ago` : `in ${n} days`;
}

const SLOTS = ["morning", "night"];

async function sent(date: string, today: string, ctx: LookupContext): Promise<string> {
  const found = await ctx.readings(date).catch(() => null);
  // A failed read is not an empty day: saying none was sent would be untrue.
  if (!found) return "The reading stored for that day could not be read just now. Say so; do not say none was sent. What follows is computed now from that day's sky.";
  if (!found.length) return "No reading was sent to them that day. What follows is computed now from that day's sky: say so once, and do not present it as a reading they received.";
  const rank = (slot: string) => (SLOTS.includes(slot) ? SLOTS.indexOf(slot) : SLOTS.length);
  const ordered = [...found].sort((a, b) => rank(a.slot) - rank(b.slot));
  return [
    "This is the reading they were sent that day. Give it faithfully, and translate it faithfully when they write in another language:",
    ...ordered.map((r) => [`[${r.slot}] ${r.title}`, r.body, ...(r.detail ? [r.detail] : [])].join("\n")),
    // The job sends the night reading later in the day; until then it is not missing.
    ...(date === today && !found.some((r) => r.slot === "night") ? ["The night reading for today has not been sent yet."] : []),
  ].join("\n\n");
}

/** The same place and tradition as SKY TODAY in the chat, on another day. */
async function skyOn(who: Subject, date: string, ctx: LookupContext): Promise<string> {
  try {
    return `SKY ON THAT DAY over their birth chart:\n${describeGochara(who.chart, await transitChart({ ...ctx.skyPlace, day: date }))}`;
  } catch {
    return "That day's sky could not be computed just now. Say so in one line.";
  }
}

/** Where they live (else the birthplace), as muhurat is when no town is given. A failure only loses this line. */
async function panchangLine(date: string, ctx: LookupContext): Promise<string | null> {
  const { place } = homeOf(ctx);
  const p = await openSky().then((sky) => panchangDay(sky, date, place)).catch(() => null);
  if (!p) return null;
  const weekday = DateTime.fromISO(date, { zone: "utc" }).setLocale("en").toFormat("cccc");
  return `Panchang that day at ${place.name}: ${weekday}, tithi ${p.tithi.name}, nakshatra ${p.nakshatra.name}.`;
}
