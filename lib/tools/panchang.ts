import "server-only";
import { DateTime } from "luxon";
import { isGoodChoghadiya, jdOfDateTime, lunarMonth, openSky, panchangDay } from "@/lib/panchang/panchang";
import type { City } from "./cities";

/** Today's panchang for a city, as plain data for the page. Null where the sun does not rise. */
export async function panchangFor(city: Pick<City, "lat" | "lng" | "timezone">, now = DateTime.now()) {
  const sky = await openSky();
  const date = now.setZone(city.timezone).toISODate()!;
  const day = panchangDay(sky, date, city);
  if (!day) return null;
  const t = (d: DateTime) => d.toFormat("HH:mm");
  const span = (s: { from: DateTime; to: DateTime }) => ({ from: t(s.from), to: t(s.to) });
  const same = (d: DateTime) => d.toISODate() === date;
  const month = lunarMonth(sky, jdOfDateTime(day.sunrise));
  return {
    date,
    weekday: day.weekday,
    sunrise: t(day.sunrise),
    sunset: t(day.sunset),
    tithi: { index: day.tithi.index, until: t(day.tithi.until), nextDay: !same(day.tithi.until) },
    nakshatra: { name: day.nakshatra.name, until: t(day.nakshatra.until), nextDay: !same(day.nakshatra.until) },
    yoga: { index: day.yoga.index, until: t(day.yoga.until), nextDay: !same(day.yoga.until) },
    month,
    rahuKaal: span(day.rahuKaal),
    abhijit: day.abhijit ? span(day.abhijit) : null,
    bhadra: day.bhadra.map(span),
    choghadiya: day.choghadiya.map((c) => ({ name: c.name, good: isGoodChoghadiya(c.name), ...span(c) })),
  };
}
export type PanchangData = NonNullable<Awaited<ReturnType<typeof panchangFor>>>;
