import type { I18n } from "./core";
import { NAME_MESSAGES, type NameMessageKey } from "@/lib/profiles/name";

/**
 * Errors the web forms show, in the reader's language. The server actions
 * put a short code in the query string (or the parser's English message,
 * which the API routes return to the iPhone as is); this turns either into a
 * sentence. A message from Supabase that is not recognised is shown as it
 * came in English, and in Hindi or Gujarati as a general "try again".
 */
export function authErrorMessage(i: I18n, raw: string): string {
  const e = i.t.auth.errors;
  if (raw === "missing") return e.missing;
  if (raw === "password") return e.password;
  if (raw === "rateLimit") return e.rateLimit;
  if (raw === "phoneMissing") return e.phoneMissing;
  if (raw === "phoneInvalid") return e.phoneInvalid;
  if (raw === "phoneUnavailable") return e.phoneUnavailable;
  if (raw === "phoneExpired") return e.phoneExpired;
  if (raw === "codeLength") return e.codeLength;
  if (raw === "codeInvalid") return e.codeInvalid;
  if (raw === "emailInvalid") return e.emailInvalid;
  if (raw === "emailExpired") return e.emailExpired;
  if (raw === "emailCodeLength") return e.emailCodeLength;
  if (raw === "linkExpired") return e.linkExpired;
  if (raw === "emailDisposable") return e.emailDisposable;
  if (raw === "codeGone") return e.codeGone;
  if (raw === "sendBusy") return e.sendBusy;
  if (raw === "sendFailed") return e.sendFailed;
  if (raw === "verifyFailed") return e.verifyFailed;
  if (raw === "passwordShort") return e.passwordShort;
  if (raw === "passwordMismatch") return e.passwordMismatch;
  if (raw === "passwordSame") return e.passwordSame;
  if (raw === "passwordWeak") return e.passwordWeak;
  const m = raw.toLowerCase();
  // The sign-up hook's refusal (migration 0027), should it arrive unmapped.
  if (m.includes("permanent email address")) return e.emailDisposable;
  if (m.includes("rate limit") || m.includes("too many")) return i.locale === "en" ? raw : e.rateLimit;
  if (m.includes("password should be")) return i.locale === "en" ? raw : e.weakPassword;
  if (m.includes("invalid format") || m.includes("invalid email") || m.includes("is invalid")) {
    return i.locale === "en" ? raw : e.invalidEmail;
  }
  return i.locale === "en" && raw !== "other" ? raw : e.other;
}

/** A birth-details or person-form error from lib/profiles (birth.ts, store.ts). */
export function birthErrorMessage(i: I18n, raw: string): string {
  const e = i.t.intake.errors;
  if (i.locale === "en") return raw;
  const field = raw.startsWith("Missing required field: ") ? raw.slice("Missing required field: ".length) : null;
  if (field === "first_name") return e.firstName;
  if (field === "last_name") return e.lastName;
  if (field === "birth_date") return e.birthDate;
  if (field === "birth_time") return e.birthTime;
  if (field && ["place_name", "lat", "lng", "timezone"].includes(field)) return e.place;
  if (raw.startsWith("Names must")) return e.nameLength;
  if (raw.startsWith("birth_date")) return e.birthDatePast;
  if (raw.startsWith("birth_time")) return e.birthTime;
  if (raw.startsWith("lat") || raw.startsWith("timezone")) return e.place;
  if (raw.startsWith("label")) return e.label;
  return e.other;
}

/** lib/profiles/name.ts's messages, as `intake.errors` keys in each language. */
export const NAME_ERROR_KEYS: Record<NameMessageKey, "firstName" | "lastName" | "nameLetters" | "notFirstName" | "notLastName" | "nameTooLong"> = {
  missingFirst: "firstName",
  missingLast: "lastName",
  letters: "nameLetters",
  notFirst: "notFirstName",
  notLast: "notLastName",
  tooLong: "nameTooLong",
};

/** A name message from lib/profiles/name.ts in the reader's language; null for any other text. */
export function nameErrorMessage(i: I18n, raw: string): string | null {
  const key = (Object.keys(NAME_MESSAGES) as NameMessageKey[]).find((k) => NAME_MESSAGES[k] === raw);
  return key ? i.t.intake.errors[NAME_ERROR_KEYS[key]] : null;
}
