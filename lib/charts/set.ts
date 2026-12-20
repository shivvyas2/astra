import { ashtakavarga, type Ashtakavarga } from "../astrology/ashtakavarga";
import { chalit, type Chalit } from "../astrology/chalit";
import { VARGAS, vargaChart, type VargaChart } from "../astrology/vargas";
import type { Chart } from "../astrology/types";

export const CHART_SET_VERSION = 1;

export type ChartSet = {
  version: number;
  timeKnown: boolean;
  /** The Vedic birth chart the rest was computed from. */
  chart: Chart;
  /** All fifteen in VARGAS order; empty without a birth time. */
  vargas: VargaChart[];
  ashtakavarga: Ashtakavarga | null;
  chalit: Chalit | null;
};

const round2 = (n: number) => Math.round(n * 100) / 100;

/** Every chart the Charts tab draws, from one stored Vedic birth chart. */
export function buildChartSet(chart: Chart): ChartSet {
  if (chart.tradition !== "vedic") throw new Error("A chart set needs a Vedic birth chart");
  const timeKnown = chart.timeKnown !== false;
  const vargas = timeKnown ? VARGAS.map((v) => vargaChart(chart, v)).filter((v): v is VargaChart => v !== null) : [];
  const c = chalit(chart);
  return {
    version: CHART_SET_VERSION,
    timeKnown,
    chart,
    vargas,
    ashtakavarga: ashtakavarga(chart),
    chalit: c && { ...c, houses: c.houses.map((h) => ({ ...h, start: round2(h.start), middle: round2(h.middle), end: round2(h.end) })) },
  };
}
