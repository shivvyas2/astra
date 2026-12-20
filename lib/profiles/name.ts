/**
 * What counts as a person's own name. No check can prove a name is real; this
 * one refuses what plainly is not a name (digits, links, emoji, "test",
 * "aaaa") and nothing a real person is called, in any script.
 *
 * Used for the account's own name only (lib/profiles/birth.ts, `ownName`).
 * Saved people (a partner, a parent) are not checked here.
 */

export type NamePart = "first" | "last";

export type NameProblem =
  | "missing"
  | "characters"
  | "noLetter"
  | "tooShort"
  | "tooLong"
  | "repeated"
  | "placeholder"
  | "address";

export type NameCheck = { ok: true; value: string } | { ok: false; reason: NameProblem };

export const MAX_NAME_LENGTH = 40;

/**
 * First names that are a placeholder, not a name. Kept this short on purpose:
 * it is not a profanity filter.
 */
export const PLACEHOLDER_NAMES = [
  "test", "testing", "tester", "asdf", "qwerty", "user", "admin", "null", "undefined", "anonymous", "unknown", "name", "firstname",
] as const;

/** Letters of any script, combining marks, space, hyphen, apostrophes (' and ’) and full stop. */
const ALLOWED = /^[\p{L}\p{M} '\u2019.-]+$/u;
const LETTER = /\p{L}/gu;
const LATIN_LETTER = /\p{Script=Latin}/u;
const REPEATED = /(\p{L})\1{3,}/u;
/**
 * A full stop straight after two or more letters and before another letter:
 * "www.x.co", "asha.com". Initials ("J.R.") and "St. John" are not caught.
 */
const ADDRESS = /\p{L}{2,}\.\p{L}/u;

/** Unicode NFC, trimmed, every run of whitespace one space. */
export function normaliseName(raw: string): string {
  return raw.normalize("NFC").replace(/\s+/gu, " ").trim();
}

export function checkName(part: NamePart, raw: string): NameCheck {
  const value = normaliseName(raw);
  if (!value) return { ok: false, reason: "missing" };
  if (!ALLOWED.test(value)) return { ok: false, reason: "characters" };
  if ([...value].length > MAX_NAME_LENGTH) return { ok: false, reason: "tooLong" };
  const letters = value.match(LETTER) ?? [];
  if (letters.length === 0) return { ok: false, reason: "noLetter" };
  if (part === "first" && letters.length < 2 && letters.every((l) => LATIN_LETTER.test(l))) {
    return { ok: false, reason: "tooShort" };
  }
  if (REPEATED.test(value.toLowerCase())) return { ok: false, reason: "repeated" };
  if (ADDRESS.test(value)) return { ok: false, reason: "address" };
  if (part === "first" && (PLACEHOLDER_NAMES as readonly string[]).includes(value.toLowerCase())) {
    return { ok: false, reason: "placeholder" };
  }
  return { ok: true, value };
}

/**
 * The account's own name, as a form sends it back. A part that matches the
 * stored one (`before`) is passed as it is, so a name saved before this rule
 * never stops someone saving anything else; a new or changed part is checked.
 * An empty part is left to the caller, which knows whether it is required.
 */
export function checkOwnName(part: NamePart, sent: string, before: string | undefined): NameCheck {
  if (!sent.trim()) return { ok: true, value: sent };
  if (before !== undefined && normaliseName(sent) === normaliseName(before)) return { ok: true, value: sent };
  return checkName(part, sent);
}

/**
 * The English the server answers with. The iPhone app shows it as it is, so
 * each reads on its own. The same sentences are `intake.errors` in
 * lib/i18n/en.ts, with Hindi and Gujarati beside them.
 */
export const NAME_MESSAGES = {
  missingFirst: "Please enter your first name.",
  missingLast: "Please enter your last name.",
  letters: "Use letters only for your name.",
  notFirst: "That doesn't look like a name. Please enter your real first name.",
  notLast: "That doesn't look like a name. Please enter your real last name.",
  tooLong: `Keep your name to ${MAX_NAME_LENGTH} characters or fewer.`,
} as const;

export type NameMessageKey = keyof typeof NAME_MESSAGES;

/** Which message a problem with a part of the name gets. */
export function nameMessageKey(part: NamePart, reason: NameProblem): NameMessageKey {
  if (reason === "missing") return part === "first" ? "missingFirst" : "missingLast";
  if (reason === "characters") return "letters";
  if (reason === "tooLong") return "tooLong";
  return part === "first" ? "notFirst" : "notLast";
}

export function nameMessage(part: NamePart, reason: NameProblem): string {
  return NAME_MESSAGES[nameMessageKey(part, reason)];
}
