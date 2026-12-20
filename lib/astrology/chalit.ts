import { signIndex } from "./constants";
import type { Chart } from "./types";

export type ChalitHouse = { house: number; start: number; middle: number; end: number }; // longitudes, 0 to 360
export type ChalitPlanet = { name: string; house: number; rashiHouse: number; moved: boolean };
export type Chalit = { houses: ChalitHouse[]; planets: ChalitPlanet[] };

/** The longitude brought into 0 up to (not including) 360. */
function norm(deg: number): number {
  return ((deg % 360) + 360) % 360;
}

/** The distance walked going forward (increasing longitude) from a to b, in 0 up to (not including) 360. */
function forward(a: number, b: number): number {
  return norm(b - a);
}

/** The twelve house middles, house 1 first. Null when the Midheaven is not within 180° behind the Ascendant. */
export function chalitMiddles(asc: number, mc: number): number[] | null {
  const ascendant = norm(asc);
  const midheaven = norm(mc);

  // How far the Ascendant is ahead of the Midheaven. Houses 10, 11 and 12 share this arc.
  const rising = forward(midheaven, ascendant);
  if (rising <= 0 || rising >= 180) return null;
  // From the Ascendant on to the point opposite the Midheaven. Houses 1, 2 and 3 share this one.
  const setting = 180 - rising;

  const middles = new Array<number>(12);
  for (let step = 0; step < 3; step++) {
    const tenthOn = norm(midheaven + (rising * step) / 3); // houses 10, 11, 12
    const firstOn = norm(ascendant + (setting * step) / 3); // houses 1, 2, 3
    middles[9 + step] = tenthOn;
    middles[step] = firstOn;
    middles[3 + step] = norm(tenthOn + 180); // houses 4, 5, 6 sit opposite 10, 11, 12
    middles[6 + step] = norm(firstOn + 180); // houses 7, 8, 9 sit opposite 1, 2, 3
  }
  return middles;
}

export function chalit(chart: Chart): Chalit | null {
  if (chart.tradition !== "vedic" || chart.timeKnown === false || chart.houses.length !== 12) return null;
  const middles = chalitMiddles(chart.houses[0], chart.houses[9]);
  if (!middles) return null;

  // A house runs from halfway after the previous middle to halfway before the next.
  const houses: ChalitHouse[] = middles.map((middle, i) => {
    const prev = middles[(i + 11) % 12];
    const next = middles[(i + 1) % 12];
    return {
      house: i + 1,
      start: norm(prev + forward(prev, middle) / 2),
      middle,
      end: norm(middle + forward(middle, next) / 2),
    };
  });

  // Start-inclusive, end-exclusive, and the span may wrap past 360.
  const houseOf = (longitude: number): number => {
    const found = houses.find((h) => forward(h.start, longitude) < forward(h.start, h.end));
    return found ? found.house : 0;
  };

  const planets: ChalitPlanet[] = chart.planets.map((p) => {
    const house = houseOf(norm(signIndex(p.sign) * 30 + p.degree));
    return { name: p.name, house, rashiHouse: p.house, moved: house !== p.house };
  });

  return { houses, planets };
}
