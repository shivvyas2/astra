import type { BirthInput } from "../../astrology/types";

/** Invented births for tests and fixtures. They are not real people. */
export const BIRTH_NORTH: BirthInput = { birthDate: "1991-03-14", birthTime: "06:20", lat: 26.91, lng: 75.79, timezone: "Asia/Kolkata" };
export const BIRTH_SOUTH: BirthInput = { birthDate: "1984-09-02", birthTime: "17:45", lat: -33.87, lng: 151.21, timezone: "Australia/Sydney" };
export const BIRTH_NORTH_NO_TIME: BirthInput = { ...BIRTH_NORTH, timeKnown: false };
