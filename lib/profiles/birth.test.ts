import { describe, it, expect } from "vitest";
import { DateTime } from "luxon";
import { APPROX_TIMES, MIN_AGE, UNKNOWN_TIME, approxFromTime, parseBirthFields, parseTimeKnown } from "./birth";

const valid = {
  first_name: "Shiv",
  last_name: "Vyas",
  birth_date: "1998-02-09",
  birth_time: "06:30",
  place_name: "Mumbai, India",
  lat: "19.076",
  lng: "72.8777",
  timezone: "Asia/Kolkata",
};

/** 40 visible characters and 160 UTF-16 units: five different Telugu conjunct syllables in turn. */
const SYLLABLES = ["\u0C15\u0C4D\u0C37\u0C4D\u0C2E\u0C40", "\u0C38\u0C4D\u0C35\u0C3E", "\u0C2C\u0C4D\u0C30", "\u0C39\u0C4D\u0C2E", "\u0C23\u0C4D\u0C2F\u0C02"];
const LONG_TELUGU = Array.from({ length: 40 }, (_, i) => SYLLABLES[i % SYLLABLES.length]).join("");

const form = (fields: Record<string, string>) => {
  const fd = new FormData();
  for (const [k, v] of Object.entries(fields)) fd.set(k, v);
  return fd;
};

describe("parseBirthFields", () => {
  it("accepts a complete form, treating a missing flag as a known time", () => {
    const r = parseBirthFields(form(valid));
    expect(r).toEqual({
      ok: true,
      value: {
        firstName: "Shiv", lastName: "Vyas", birthDate: "1998-02-09", birthTime: "06:30", birthTimeKnown: true,
        placeName: "Mumbai, India", lat: 19.076, lng: 72.8777, timezone: "Asia/Kolkata",
      },
    });
  });

  it("accepts JSON with numbers, and Postgres's HH:mm:ss", () => {
    const r = parseBirthFields({ ...valid, lat: 19.076, lng: 72.8777, birth_time: "06:30:00" });
    expect(r.ok && r.value.birthTime).toBe("06:30");
  });

  it("requires a time when the time is known", () => {
    const { birth_time: _t, ...rest } = valid;
    void _t;
    expect(parseBirthFields(form(rest))).toEqual({ ok: false, error: "Missing required field: birth_time" });
    expect(parseBirthFields(form({ ...valid, birth_time: "25:00" }))).toEqual({ ok: false, error: "birth_time must be HH:mm" });
  });

  it("casts an unknown time for noon, ignoring any time sent", () => {
    const r = parseBirthFields(form({ ...valid, birth_time_known: "false", birth_time: "06:30" }));
    expect(r.ok && r.value).toMatchObject({ birthTimeKnown: false, birthTime: UNKNOWN_TIME });
  });

  it("casts an unknown time for the middle of the rough part of day chosen", () => {
    for (const [approx, time] of Object.entries(APPROX_TIMES)) {
      const r = parseBirthFields({ ...valid, birth_time_known: false, birth_time_approx: approx });
      expect(r.ok && r.value).toMatchObject({ birthTimeKnown: false, birthTime: time });
      expect(approxFromTime(`${time}:00`)).toBe(approx);
    }
    expect(approxFromTime("12:00:00")).toBeNull();
    expect(parseBirthFields({ ...valid, birth_time_known: "false", birth_time_approx: "dawn" })).toEqual({
      ok: false,
      error: "birth_time_approx must be morning, afternoon, evening or night",
    });
  });

  it("rejects impossible dates, coordinates and zones", () => {
    const today = DateTime.fromISO("2026-10-05", { zone: "utc" });
    expect(parseBirthFields(form({ ...valid, birth_date: "1998-02-30" }), { today }).ok).toBe(false);
    expect(parseBirthFields(form({ ...valid, birth_date: "2030-01-01" }), { today }).ok).toBe(false);
    expect(parseBirthFields(form({ ...valid, lat: "not-a-number" }))).toEqual({ ok: false, error: "lat and lng must be numbers" });
    expect(parseBirthFields(form({ ...valid, lat: "91" })).ok).toBe(false);
    expect(parseBirthFields(form({ ...valid, timezone: "Mars/Olympus" })).ok).toBe(false);
  });

  it("makes the last name optional only when asked", () => {
    expect(parseBirthFields(form({ ...valid, last_name: "" })).ok).toBe(false);
    expect(parseBirthFields(form({ ...valid, last_name: "" }), { requireLastName: false }).ok).toBe(true);
  });
});

describe("parseTimeKnown", () => {
  it("reads false only from an explicit false", () => {
    expect(parseTimeKnown(undefined)).toBe(true);
    expect(parseTimeKnown(null)).toBe(true);
    expect(parseTimeKnown("true")).toBe(true);
    expect(parseTimeKnown("false")).toBe(false);
    expect(parseTimeKnown("0")).toBe(false);
    expect(parseTimeKnown(false)).toBe(false);
  });
});

describe("the account's own birth year", () => {
  const today = DateTime.fromISO("2026-11-25", { zone: "utc" });
  const on = (birth_date: string, minAge?: number) => parseBirthFields({ ...valid, birth_date }, { today, minAge });
  it("cannot be this year's, or under the age in the Terms", () => {
    expect(on("2026-10-11", MIN_AGE)).toEqual({ ok: false, error: "Check the birth year: 2026. Astrya is for people 13 and older." });
    expect(on("2013-11-26", MIN_AGE).ok).toBe(false);
    expect(on("2013-11-25", MIN_AGE).ok).toBe(true);
  });
  it("does not limit a saved person, who may be a child", () => {
    expect(on("2025-01-01").ok).toBe(true);
  });
});

describe("parseBirthFields: the account's own name", () => {
  const own = { ...valid, first_name: "Kavya", last_name: "Rao" };

  it("checks a new name, and keeps the rule off for anyone else", () => {
    const mine = parseBirthFields(form({ ...own, first_name: "Kavya123" }), { ownName: { stored: null } });
    expect(mine).toEqual({ ok: false, error: "Use letters only for your name." });
    expect(parseBirthFields(form({ ...own, first_name: "Kavya123" })).ok).toBe(true);
  });

  it("says which part is not a name", () => {
    expect(parseBirthFields(form({ ...own, first_name: "test" }), { ownName: { stored: null } })).toEqual({
      ok: false, error: "That doesn't look like a name. Please enter your real first name.",
    });
    expect(parseBirthFields(form({ ...own, last_name: "zzzz" }), { ownName: { stored: null } })).toEqual({
      ok: false, error: "That doesn't look like a name. Please enter your real last name.",
    });
    expect(parseBirthFields(form({ ...own, last_name: "Abcdefghij".repeat(4) + "k" }), { ownName: { stored: null } })).toEqual({
      ok: false, error: "Keep your name to 40 characters or fewer.",
    });
  });

  it("saves the name normalised", () => {
    const r = parseBirthFields(form({ ...own, first_name: "  Rene\u0301e   Devi " }), { ownName: { stored: null } });
    expect(r.ok && r.value.firstName).toBe("Ren\u00e9e Devi");
  });

  it("lets an unchanged stored name through, so other changes still save", () => {
    const stored = { firstName: "Kavya123", lastName: "Rao" };
    const r = parseBirthFields(form({ ...own, first_name: "Kavya123", place_name: "Pune, India" }), { ownName: { stored } });
    expect(r.ok && r.value.firstName).toBe("Kavya123");
  });

  it("refuses a stored bad name changed to another bad name", () => {
    const stored = { firstName: "Kavya123", lastName: "Rao" };
    const r = parseBirthFields(form({ ...own, first_name: "Kavya1234" }), { ownName: { stored } });
    expect(r).toEqual({ ok: false, error: "Use letters only for your name." });
  });

  it("still checks a changed last name when the first is unchanged", () => {
    const stored = { firstName: "Kavya123", lastName: "Rao" };
    const r = parseBirthFields(form({ ...own, first_name: "Kavya123", last_name: "R@o" }), { ownName: { stored } });
    expect(r).toEqual({ ok: false, error: "Use letters only for your name." });
  });

  it("keeps the last name required, as before", () => {
    const r = parseBirthFields(form({ ...own, last_name: "" }), { ownName: { stored: null } });
    expect(r).toEqual({ ok: false, error: "Missing required field: last_name" });
  });

  it("answers a long name in Indic letters with the name-length message, not the storage one", () => {
    const r = parseBirthFields(form({ ...own, first_name: "\u0C15\u0C3F".repeat(41) }), { ownName: { stored: null } });
    expect(r).toEqual({ ok: false, error: "Keep your name to 40 characters or fewer." });
  });

  it("stores a 40-character Telugu name whole, past the 80-unit limit other names keep", () => {
    expect(LONG_TELUGU.length).toBeGreaterThan(80);
    const r = parseBirthFields(form({ ...own, first_name: LONG_TELUGU }), { ownName: { stored: null } });
    expect(r.ok && r.value.firstName).toBe(LONG_TELUGU);
  });

  it("refuses an own name past 240 units with the name-length message", () => {
    const heavy = ["\u0C15\u0C4D\u0C37\u0C4D\u0C2E\u0C4D\u0C2F\u0C3E", "\u0C38\u0C4D\u0C24\u0C4D\u0C30\u0C4D\u0C2F\u0C02", "\u0C26\u0C4D\u0C35\u0C4D\u0C30\u0C4D\u0C2F\u0C4B"];
    const name = Array.from({ length: 40 }, (_, i) => heavy[i % 3]).join("");
    expect(name.length).toBeGreaterThan(240);
    expect(parseBirthFields(form({ ...own, last_name: name }), { ownName: { stored: null } })).toEqual({
      ok: false, error: "Keep your name to 40 characters or fewer.",
    });
  });

  it("keeps the 80-unit limit for a saved person", () => {
    expect(parseBirthFields(form({ ...own, first_name: LONG_TELUGU }), { requireLastName: false })).toEqual({
      ok: false, error: "Names must be 80 characters or fewer",
    });
  });
});
