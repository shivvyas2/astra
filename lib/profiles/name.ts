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
  | "invisible"
  | "marks"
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

/**
 * Letters of any script, combining marks, space, hyphen, apostrophes (' and ’),
 * full stop, and the two joiners (U+200C, U+200D) that Indic, Sinhala and
 * Persian spellings need. Every other invisible format character is refused.
 */
const ALLOWED = /^[\p{L}\p{M} '\u2019.\u200C\u200D-]+$/u;
const JOINER = /[\u200C\u200D]/u;
const LETTER_OR_MARK = /[\p{L}\p{M}]/u;
const LETTER = /\p{L}/gu;
const LATIN_LETTER = /\p{Script=Latin}/u;
/** Hangul fillers: letters to Unicode, blank to a reader. */
const FILLER = /[\u3164\u115F\u1160\uFFA0]/u;
const MAX_MARKS_IN_A_ROW = 6;
const MARK_RUN = new RegExp(`\\p{M}{${MAX_MARKS_IN_A_ROW + 1},}`, "u");
/**
 * A web address, word by word: one that starts with "www.", or that ends in
 * a full stop and a common ending with at least two letters before the stop
 * ("asha.com", "spam.example.in"). "Md.Rahim", "Dr.Asha", "S.P.Balu" and
 * "x.co" are not caught.
 */
const ADDRESS_ENDING = /\p{L}{2}\.(com|net|org|info|biz|xyz|io|co|in|ly|app|dev|me|ru)$/u;

function looksLikeAddress(value: string): boolean {
  return value
    .toLowerCase()
    .split(" ")
    .some((word) => word.startsWith("www.") || ADDRESS_ENDING.test(word));
}

/** Scripts that never need a joiner: one hidden inside could slip a word past the other rules ("te\u200Dst"). */
const NO_JOINER_SCRIPT = /[\p{Script=Latin}\p{Script=Greek}\p{Script=Cyrillic}]/u;
const SHARED_MARK = /[\p{Script=Inherited}\p{Script=Common}]/u;

/**
 * Whether the character at `i` is a letter or mark of a script that uses
 * joiners. A mark is judged by its own script; a mark shared between scripts
 * (Inherited or Common) by the nearest letter before it.
 */
function joinsHere(chars: string[], i: number): boolean {
  const c = chars[i];
  if (c === undefined || !LETTER_OR_MARK.test(c)) return false;
  if (/\p{M}/u.test(c) && SHARED_MARK.test(c)) {
    for (let j = i - 1; j >= 0; j--) if (/\p{L}/u.test(chars[j])) return !NO_JOINER_SCRIPT.test(chars[j]);
    return false;
  }
  return !NO_JOINER_SCRIPT.test(c);
}

/** Each joiner sits between two letters or marks of a script that uses joiners. */
function joinersInPlace(value: string): boolean {
  const chars = [...value];
  return chars.every((c, i) => !JOINER.test(c) || (i > 0 && joinsHere(chars, i - 1) && joinsHere(chars, i + 1)));
}

/**
 * One visible character with a letter in it, four or more times in a row
 * ("aaaa", or a Telugu syllable four times). Counted in grapheme clusters, so
 * a syllable made of a letter and its marks counts as one.
 */
function repeatsFourTimes(value: string): boolean {
  const chars = graphemes(value.toLowerCase());
  let run = 1;
  for (let i = 1; i < chars.length; i++) {
    run = chars[i] === chars[i - 1] ? run + 1 : 1;
    if (run >= 4 && /\p{L}/u.test(chars[i])) return true;
  }
  return false;
}

const segmenter =
  typeof Intl !== "undefined" && typeof Intl.Segmenter === "function" ? new Intl.Segmenter(undefined, { granularity: "grapheme" }) : null;

/**
 * The length a person would count: visible characters (grapheme clusters), so
 * "కి" is one. Code points where Intl.Segmenter is missing.
 */
export function nameLength(value: string): number {
  return graphemes(value).length;
}

function graphemes(value: string): string[] {
  return segmenter ? [...segmenter.segment(value)].map((g) => g.segment) : [...value];
}

/**
 * Whitespace that is collapsed and trimmed: JavaScript's \s without U+FEFF,
 * which is an invisible format character and is refused, not tidied away.
 */
const SPACE = "\\t\\n\\v\\f\\r \\u00A0\\u1680\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000";
const SPACE_RUN = new RegExp(`[${SPACE}]+`, "gu");
const EDGE_SPACE = new RegExp(`^[${SPACE}]+|[${SPACE}]+$`, "gu");

/** Unicode NFC, trimmed, every run of whitespace one space. */
export function normaliseName(raw: string): string {
  return raw.normalize("NFC").replace(EDGE_SPACE, "").replace(SPACE_RUN, " ");
}

export function checkName(part: NamePart, raw: string): NameCheck {
  const value = normaliseName(raw);
  if (!value) return { ok: false, reason: "missing" };
  if (!ALLOWED.test(value) || !joinersInPlace(value)) return { ok: false, reason: "characters" };
  if (FILLER.test(value)) return { ok: false, reason: "invisible" };
  if (MARK_RUN.test(value)) return { ok: false, reason: "marks" };
  if (nameLength(value) > MAX_NAME_LENGTH) return { ok: false, reason: "tooLong" };
  const letters = value.match(LETTER) ?? [];
  if (letters.length === 0) return { ok: false, reason: "noLetter" };
  if (part === "first" && letters.length < 2 && letters.every((l) => LATIN_LETTER.test(l))) {
    return { ok: false, reason: "tooShort" };
  }
  if (repeatsFourTimes(value)) return { ok: false, reason: "repeated" };
  if (looksLikeAddress(value)) return { ok: false, reason: "address" };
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
