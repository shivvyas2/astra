import "server-only";
import { DateTime } from "luxon";
import { SIGNS, signIndex } from "@/lib/astrology/constants";
import { computeChart } from "@/lib/astrology/chart";
import { sadeSatiFor } from "@/lib/astrology/saturn";
import type { BirthInput, Chart } from "@/lib/astrology/types";
import { mangalDosha } from "@/lib/compat/ashtakoot";
import { computeCompatibility, type Compatibility } from "@/lib/compat/compatibility";
import { writeChart, type ChartBlock } from "@/lib/lookups/chartBlock";
import { splitCharts } from "@/lib/lookups/chartBlock";
import type { BirthFields } from "@/lib/profiles/birth";

/** What the free kundli shows: computed, nothing written by a model, nothing kept. */
export type FreeKundli = {
  name: string;
  timeKnown: boolean;
  chart: ChartBlock;
  lagna: string | null;
  moonSign: string;
  sunSign: string;
  nakshatra: string | null;
  planets: { name: string; sign: string; degree: number; house: number; retrograde: boolean; nakshatra: string | null }[];
  dasha: { mahadasha: string; mahadashaEnd: string; antardasha: string; antardashaEnd: string } | null;
  mangal: boolean;
  sadeSati: { now: boolean; from: string | null; to: string | null };
};

export const birthOf = (b: BirthFields): BirthInput => ({
  birthDate: b.birthDate,
  birthTime: b.birthTime,
  lat: b.lat,
  lng: b.lng,
  timezone: b.timezone,
  ...(b.birthTimeKnown ? {} : { timeKnown: false }),
});

export async function freeKundli(b: BirthFields, today = DateTime.utc().toISODate()!): Promise<FreeKundli> {
  const chart = await computeChart(birthOf(b), "vedic");
  const known = chart.timeKnown !== false;
  const first = signIndex(known ? chart.ascendant.sign : chart.moonSign);
  const houses = Array.from({ length: 12 }, (_, i) => {
    const sign = SIGNS[(first + i) % 12];
    return { house: i + 1, sign, items: chart.planets.filter((p) => p.sign === sign).map((p) => (p.retrograde && p.name !== "Rahu" && p.name !== "Ketu" ? `${p.name} (R)` : p.name)) };
  });
  const block = splitCharts(writeChart(known ? "D1" : "Moon", b.firstName, houses))[0] as ChartBlock;
  const cycles = await sadeSatiFor(chart.moonSign, b.birthDate);
  const current = cycles.find((c) => c.from <= today && today < c.to);
  const next = cycles.find((c) => c.from > today);
  const moon = chart.planets.find((p) => p.name === "Moon");
  return {
    name: b.firstName,
    timeKnown: known,
    chart: block,
    lagna: known ? chart.ascendant.sign : null,
    moonSign: chart.moonSign,
    sunSign: chart.sunSign,
    nakshatra: known || !chart.moonDay?.changesNakshatra ? moon?.nakshatra ?? null : null,
    planets: chart.planets.map((p) => ({ name: p.name, sign: p.sign, degree: p.degree, house: p.house, retrograde: p.retrograde && p.name !== "Rahu" && p.name !== "Ketu", nakshatra: p.nakshatra ?? null })),
    dasha: chart.dasha ?? null,
    mangal: mangalDosha(chart).present,
    sadeSati: current ? { now: true, from: current.from, to: current.to } : { now: false, from: next?.from ?? null, to: next?.to ?? null },
  };
}

async function pair(b: BirthFields): Promise<{ vedic: Chart; western: Chart }> {
  const birth = birthOf(b);
  const [vedic, western] = await Promise.all([computeChart(birth, "vedic"), computeChart(birth, "western")]);
  return { vedic, western };
}

/** Guna Milan for two people. The first is read as the groom's, as a printed table does; the swap is given too. */
export async function freeMatching(a: BirthFields, b: BirthFields): Promise<Compatibility> {
  const [ca, cb] = await Promise.all([pair(a), pair(b)]);
  return computeCompatibility({ you: { name: a.firstName, chart: ca }, them: { name: b.firstName, chart: cb }, groom: "you" });
}
