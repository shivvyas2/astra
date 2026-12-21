import "server-only";
import { englishForRegion } from "./config";
import type { I18n } from "./core";

/**
 * Where a request comes from, as Vercel's edge reports it: the country
 * (`x-vercel-ip-country`) decides the order dates are written in, and the
 * time zone (`x-vercel-ip-timezone`) the day a moment falls on. Nothing is
 * stored; without the headers (local development, tests) both are null and
 * every date reads as it did before.
 *
 * The headers are trusted only this far: a country is two capital letters,
 * and a zone is one Intl can format in.
 */
export type RequestRegion = { region: string | null; zone: string | null };

export function parseRegion(value: string | null | undefined): string | null {
  return typeof value === "string" && /^[A-Z]{2}$/.test(value) ? value : null;
}

/** Longer than any IANA name; a header past it is not tried at all. */
const MAX_ZONE = 64;

export function parseZone(value: string | null | undefined): string | null {
  if (typeof value !== "string" || !value || value.length > MAX_ZONE) return null;
  try {
    new Intl.DateTimeFormat("en", { timeZone: value });
    return value;
  } catch {
    return null;
  }
}

export function regionFromHeaders(headers: { get(name: string): string | null }): RequestRegion {
  return {
    region: parseRegion(headers.get("x-vercel-ip-country")),
    zone: parseZone(headers.get("x-vercel-ip-timezone")),
  };
}

/**
 * The order the reader expects in a written date. Month first where the
 * region's own English writes "December 18, 2026"; day first everywhere else
 * and when the region is unknown, which is how most of the world writes it.
 */
export function dateOrder(region: string | null | undefined): "month" | "day" {
  const tag = englishForRegion(region);
  if (!tag) return "day";
  const parts = new Intl.DateTimeFormat(tag, { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" }).formatToParts(new Date(Date.UTC(2026, 11, 18)));
  const at = (type: Intl.DateTimeFormatPartTypes) => parts.findIndex((p) => p.type === type);
  return at("month") < at("day") ? "month" : "day";
}

/** The zone an instant is shown in: the request's, then the profile's (their birthplace's), then UTC. */
export function displayZone(requestZone: string | null | undefined, profileZone: string | null | undefined): string {
  return parseZone(requestZone) ?? parseZone(profileZone) ?? "UTC";
}

/** An alert's day on the Today page: a moment, on the day it was where the reader is (see displayZone). */
export function alertDay(i: I18n, createdAt: string, requestZone: string | null | undefined, profileZone: string | null | undefined): string {
  return i.date(createdAt, { month: "long", day: "numeric", timeZone: displayZone(requestZone, profileZone) });
}
