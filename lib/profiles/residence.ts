import { IANAZone } from "luxon";

/**
 * Where someone lives now, and where they lived before (migration 0029).
 *
 * The birth chart is cast for the birthplace and never moves. "Today" — the
 * local date, sunrise, Rahu Kaal, muhurat and the sky over them — belongs to
 * where they live now. {@link placeForToday} is the one rule every reader of
 * "today" goes through, so the chat, the look-ups, the daily readings and the
 * alerts can never disagree about where someone is.
 */

export type Residence = {
  id?: string;
  placeName: string;
  lat: number;
  lng: number;
  timezone: string;
  /** The year they moved there, when they said. */
  sinceYear?: number | null;
  /** When it was saved; the newest saved place is the current home. */
  createdAt: string;
};

export type Place = { name: string; lat: number; lng: number; timezone: string };

/** A birth profile's own place fields, as stored. */
export type BirthPlaceFields = {
  place_name?: string | null;
  lat: number | string;
  lng: number | string;
  timezone?: string | null;
};

export type TodayPlace = Place & { isBirthplace: boolean };

/** Newest first, so `[0]` is the current home. */
export function newestFirst(residences: Residence[]): Residence[] {
  return [...residences].sort((a, b) => b.createdAt.localeCompare(a.createdAt));
}

/**
 * The place "today" is read for: the current home when one is saved and
 * usable, otherwise the birthplace, exactly as before homes existed.
 */
export function placeForToday(birth: BirthPlaceFields, residences: Residence[] = []): TodayPlace {
  const home = newestFirst(residences).find(isUsable);
  if (home) {
    return { name: home.placeName, lat: home.lat, lng: home.lng, timezone: home.timezone, isBirthplace: false };
  }
  return {
    name: String(birth.place_name ?? ""),
    lat: Number(birth.lat),
    lng: Number(birth.lng),
    timezone: String(birth.timezone || "UTC"),
    isBirthplace: true,
  };
}

function isUsable(r: Residence): boolean {
  return (
    Number.isFinite(r.lat) &&
    Number.isFinite(r.lng) &&
    Math.abs(r.lat) <= 90 &&
    Math.abs(r.lng) <= 180 &&
    IANAZone.isValidZone(r.timezone)
  );
}

/**
 * One line for the prompt, after the cached chart: where they live, since
 * when, where before, and what that changes. Empty when no home is saved, so
 * a prompt is byte-for-byte what it was before this feature.
 */
export function describeHome(birthPlaceName: string, residences: Residence[]): string {
  const [home, ...before] = newestFirst(residences).filter(isUsable);
  if (!home) return "";
  const since = home.sinceYear ? ` since ${home.sinceYear}` : "";
  const earlier = before
    .slice(0, 3)
    .map((r) => (r.sinceYear ? `${r.placeName} (from ${r.sinceYear})` : r.placeName))
    .join("; ");
  const same = sameCity(home.placeName, birthPlaceName);
  return [
    `WHERE THEY LIVE: ${home.placeName}${since}.${earlier ? ` Before that: ${earlier}.` : ""}${same ? "" : ` Born in ${birthPlaceName}.`}`,
    "Today's date, local times, sunrise, Rahu Kaal, muhurat and the sky above them are for where they live. The birth chart stays cast for the birthplace; never recast it for a move.",
    same
      ? ""
      : "A move can bear on a reading (the 4th house for home, the 9th and 12th for distance from where they were born). Mention it only when it bears on the question.",
  ]
    .filter(Boolean)
    .join("\n");
}

function sameCity(a: string, b: string): boolean {
  const first = (s: string) => s.split(",")[0].trim().toLowerCase();
  return first(a) !== "" && first(a) === first(b);
}

export type ResidenceInput = { placeName: string; lat: number; lng: number; timezone: string; sinceYear: number | null };

/** Checks a saved place from a form or JSON body. */
export function parseResidenceInput(
  src: Record<string, unknown>,
  now: Date = new Date(),
): { ok: true; value: ResidenceInput } | { ok: false; error: string } {
  const text = (key: string) => (typeof src[key] === "string" ? (src[key] as string).trim() : src[key] == null ? "" : String(src[key]).trim());
  const placeName = text("place_name");
  if (!placeName) return { ok: false, error: "Missing required field: place_name" };
  if (placeName.length > 160) return { ok: false, error: "place_name is too long" };
  const lat = Number(text("lat"));
  const lng = Number(text("lng"));
  if (!text("lat") || !text("lng") || !Number.isFinite(lat) || !Number.isFinite(lng)) {
    return { ok: false, error: "lat and lng must be numbers" };
  }
  if (Math.abs(lat) > 90 || Math.abs(lng) > 180) return { ok: false, error: "lat and lng are out of range" };
  const timezone = text("timezone");
  if (!timezone || !IANAZone.isValidZone(timezone)) return { ok: false, error: "timezone must be an IANA zone" };
  const rawYear = text("since_year");
  let sinceYear: number | null = null;
  if (rawYear) {
    const year = Number(rawYear);
    if (!Number.isInteger(year) || year < 1900 || year > now.getUTCFullYear()) {
      return { ok: false, error: "since_year must be a past year" };
    }
    sinceYear = year;
  }
  return { ok: true, value: { placeName, lat, lng, timezone, sinceYear } };
}

type Row = {
  id: string;
  user_id?: string;
  place_name: string;
  lat: number | string;
  lng: number | string;
  timezone: string;
  since_year: number | null;
  created_at: string;
};

export function fromRow(row: Row): Residence {
  return {
    id: row.id,
    placeName: row.place_name,
    lat: Number(row.lat),
    lng: Number(row.lng),
    timezone: row.timezone,
    sinceYear: row.since_year,
    createdAt: row.created_at,
  };
}

type Db = { from(table: string): any }; // eslint-disable-line @typescript-eslint/no-explicit-any

const COLUMNS = "id, user_id, place_name, lat, lng, timezone, since_year, created_at";

/**
 * The signed-in person's places, newest first. A missing table (before
 * migration 0029) reads as no places, so the birthplace is used as before.
 */
export async function loadResidences(db: Db): Promise<Residence[]> {
  try {
    const { data, error } = await db.from("residences").select(COLUMNS).order("created_at", { ascending: false }).limit(20);
    if (error) {
      if (!isMissing(error)) console.error("residences load failed", error.message);
      return [];
    }
    return ((data ?? []) as Row[]).map(fromRow);
  } catch (err) {
    // Never worth a reading: without it, today is read at the birthplace.
    console.error("residences load threw", err);
    return [];
  }
}

/** Everyone's places at once, for the hourly jobs (service role). */
export async function loadAllResidences(admin: Db): Promise<Map<string, Residence[]>> {
  const byUser = new Map<string, Residence[]>();
  let data: Row[] | null = null;
  try {
    const result = await admin.from("residences").select(COLUMNS).order("created_at", { ascending: false }).limit(5000);
    if (result.error) {
      if (!isMissing(result.error)) console.error("residences bulk load failed", result.error.message);
      return byUser;
    }
    data = result.data as Row[] | null;
  } catch (err) {
    console.error("residences bulk load threw", err);
    return byUser;
  }
  for (const row of data ?? []) {
    if (!row.user_id) continue;
    const list = byUser.get(row.user_id) ?? [];
    list.push(fromRow(row));
    byUser.set(row.user_id, list);
  }
  return byUser;
}

function isMissing(error: { code?: string; message?: string }): boolean {
  return ["42P01", "PGRST205", "PGRST204", "42703"].includes(error.code ?? "") || /does not exist|schema cache/i.test(error.message ?? "");
}

/**
 * For the hourly jobs: each profile with its lat, lng and timezone moved to
 * where they live now. Those jobs read the three only for today's sky and the
 * fallback clock; the natal chart is already cast in `chart`, so it is not
 * touched. A profile with no saved home comes back as it was.
 */
export function livingAt<T extends BirthPlaceFields & { user_id: string }>(rows: T[], byUser: Map<string, Residence[]>): T[] {
  return rows.map((row) => {
    const home = placeForToday(row, byUser.get(row.user_id));
    return home.isBirthplace ? row : { ...row, lat: home.lat, lng: home.lng, timezone: home.timezone };
  });
}
