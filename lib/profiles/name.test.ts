import { describe, it, expect, vi } from "vitest";
import { checkName, checkOwnName, NAME_MESSAGES, nameMessage, normaliseName, PLACEHOLDER_NAMES, type NamePart } from "./name";
import { en } from "@/lib/i18n/en";

/**
 * 40 visible characters and 160 UTF-16 units: five different Telugu conjunct
 * syllables (క్ష్మీ స్వా బ్ర హ్మ ణ్యం) in turn.
 */
const SYLLABLES = ["\u0C15\u0C4D\u0C37\u0C4D\u0C2E\u0C40", "\u0C38\u0C4D\u0C35\u0C3E", "\u0C2C\u0C4D\u0C30", "\u0C39\u0C4D\u0C2E", "\u0C23\u0C4D\u0C2F\u0C02"];
const LONG_TELUGU = Array.from({ length: 40 }, (_, i) => SYLLABLES[i % SYLLABLES.length]).join("");

const accepted: [NamePart, string, string][] = [
  ["first", "Asha", "Asha"],
  ["first", "Shiv", "Shiv"],
  ["first", "आशा", "आशा"],
  ["first", "શિવ", "શિવ"],
  ["first", "José", "José"],
  ["first", "Nguyễn", "Nguyễn"],
  ["first", "Anne-Marie", "Anne-Marie"],
  ["last", "O'Brien", "O'Brien"],
  ["last", "O\u2019Brien", "O\u2019Brien"],
  ["first", "Mary Ann", "Mary Ann"],
  ["first", "St. John", "St. John"],
  ["first", "J.R.", "J.R."],
  ["first", "李", "李"],
  ["last", "K", "K"],
  // "e" followed by a combining acute accent comes back as one "é".
  ["first", "Rene\u0301e", "Ren\u00e9e"],
  ["first", "  Meera  ", "Meera"],
  ["first", "Mary \t  Ann", "Mary Ann"],
  // Initials and titles written without a space, as on many IDs.
  ["first", "Md.Rahim", "Md.Rahim"],
  ["first", "md.rahim", "md.rahim"],
  ["first", "Mohd.Ali", "Mohd.Ali"],
  ["first", "Dr.Asha", "Dr.Asha"],
  ["first", "St.John", "St.John"],
  ["first", "K.Ramesh", "K.Ramesh"],
  ["first", "S.P.Balu", "S.P.Balu"],
  // One letter before the ending is not taken for an address.
  ["first", "x.co", "x.co"],
  ["first", "t.co", "t.co"],
  // Joiners between letters: Sinhala "Sri" with a zero-width joiner, Persian with a zero-width non-joiner.
  ["first", "\u0DC1\u0DCA\u200D\u0DBB\u0DD3", "\u0DC1\u0DCA\u200D\u0DBB\u0DD3"],
  ["first", "\u0639\u0644\u06CC\u200C\u0631\u0636\u0627", "\u0639\u0644\u06CC\u200C\u0631\u0636\u0627"],
  // Devanagari and Gujarati conjuncts written with a joiner after the virama.
  ["first", "\u0915\u094D\u200D\u0937\u093F\u0924\u093F\u091C", "\u0915\u094D\u200D\u0937\u093F\u0924\u093F\u091C"],
  ["first", "\u0AB6\u0ACD\u200D\u0AB0\u0AC0\u0AA7\u0AB0", "\u0AB6\u0ACD\u200D\u0AB0\u0AC0\u0AA7\u0AB0"],
  ["first", "Ravi.K", "Ravi.K"],
  // 42 code points, 19 visible characters.
  ["first", "లక్ష్మీనరసింహస్వామి వెంకటసుబ్రహ్మణ్యం శర్మ", "లక్ష్మీనరసింహస్వామి వెంకటసుబ్రహ్మణ్యం శర్మ"],
  // Decomposed Vietnamese (e, circumflex, tilde) comes back composed.
  ["first", "Nguye\u0302\u0303n Thi", "Nguy\u1EC5n Thi"],
  // Thai with a vowel and a tone mark stacked on one consonant.
  ["first", "\u0E1B\u0E34\u0E48\u0E19\u0E17\u0E34\u0E1E\u0E22\u0E4C", "\u0E1B\u0E34\u0E48\u0E19\u0E17\u0E34\u0E1E\u0E22\u0E4C"],
];

const refused: [NamePart, string, string][] = [
  ["first", "", "missing"],
  ["first", "   ", "missing"],
  ["first", "a", "tooShort"],
  ["first", "1234", "characters"],
  ["first", "Shiv123", "characters"],
  ["first", "Shiv_Vyas", "characters"],
  ["first", "http://x.co", "characters"],
  ["first", "www.x.co", "address"],
  ["last", "asha.com", "address"],
  ["first", "Asha.COM", "address"],
  ["first", "spam.example.in", "address"],
  ["first", "Meera www.kavya", "address"],
  // Joiners only between two letters or marks.
  ["first", "\u200DAsha", "characters"],
  ["first", "Asha\u200D", "characters"],
  ["first", "As\u200D\u200Dha", "characters"],
  ["first", "Asha \u200CRao", "characters"],
  ["first", "Asha\u200C Rao", "characters"],
  // Latin, Greek and Cyrillic never need a joiner; one hidden inside cannot split a word past the other rules.
  ["first", "Jo\u200Dhn", "characters"],
  ["first", "te\u200Dst", "characters"],
  ["first", "aa\u200Daa", "characters"],
  ["first", "asha.c\u200Dom", "characters"],
  ["first", "Jose\u0301\u200Dph", "characters"],
  ["first", "\u0418\u0432\u200D\u0430\u043D", "characters"],
  ["first", "Ravi.in", "address"],
  // Other invisible format characters, anywhere.
  ["first", "As\u202Eha", "characters"],
  ["first", "As\u2066ha", "characters"],
  ["first", "As\u00ADha", "characters"],
  ["first", "As\u200Bha", "characters"],
  ["first", "As\uFEFFha", "characters"],
  // Hangul fillers look like nothing at all.
  ["first", "\u3164\u3164", "invisible"],
  ["first", "As\u115Fha", "invisible"],
  ["first", "As\u1160ha", "invisible"],
  ["last", "\uFFA0", "invisible"],
  ["first", "A" + "\u0301".repeat(30), "marks"],
  // 41 visible characters, each a consonant with a vowel sign.
  ["first", "\u0C15\u0C3F".repeat(41), "tooLong"],
  ["first", "a@b.com", "characters"],
  ["first", "😀", "characters"],
  ["first", "Asha😀", "characters"],
  ["first", "aaaaaa", "repeated"],
  ["last", "Kaaaar", "repeated"],
  ["first", "test", "placeholder"],
  ["first", "ASDF", "placeholder"],
  ["first", "Unknown", "placeholder"],
  ["first", "Abcdefghij".repeat(4) + "k", "tooLong"],
  ["first", ".-'", "noLetter"],
  ["last", "-", "noLetter"],
];

describe("checkName", () => {
  it.each(accepted)("accepts %s name %j", (part, raw, value) => {
    expect(checkName(part, raw)).toEqual({ ok: true, value });
  });

  it.each(refused)("refuses %s name %j (%s)", (part, raw, reason) => {
    expect(checkName(part, raw)).toEqual({ ok: false, reason });
  });

  it("takes a one-letter last name and a one-letter first name in a script other than Latin", () => {
    expect(checkName("last", "R").ok).toBe(true);
    expect(checkName("first", "क").ok).toBe(true);
  });

  it("lets a last name be a placeholder word: the list is for first names only", () => {
    expect(checkName("last", "Name").ok).toBe(true);
  });

  it("allows exactly 40 characters, counted as a person sees them", () => {
    expect(checkName("first", "Abcdefghij".repeat(4)).ok).toBe(true);
    expect(checkName("first", LONG_TELUGU)).toEqual({ ok: true, value: LONG_TELUGU });
  });

  it("refuses one visible character repeated four or more times, in any script", () => {
    expect(checkName("first", "\u0C15\u0C4D\u0C37\u0C3F".repeat(40))).toEqual({ ok: false, reason: "repeated" });
    expect(checkName("first", "\u0C15\u0C3F".repeat(4))).toEqual({ ok: false, reason: "repeated" });
    expect(checkName("first", "\u0C15\u0C3F".repeat(3)).ok).toBe(true);
  });

  it("allows up to six combining marks in a row", () => {
    expect(checkName("first", "Ab" + "\u0301\u0302\u0303\u0304\u0306\u0307")).toMatchObject({ ok: true });
    expect(checkName("first", "Ab" + "\u0301\u0302\u0303\u0304\u0306\u0307\u0308")).toEqual({ ok: false, reason: "marks" });
  });

  it("keeps the placeholder list short", () => {
    expect(PLACEHOLDER_NAMES).toEqual([
      "test", "testing", "tester", "asdf", "qwerty", "user", "admin", "null", "undefined", "anonymous", "unknown", "name", "firstname",
    ]);
  });

  it("normalises to NFC, trims and collapses spaces", () => {
    expect(normaliseName("  Rene\u0301e \n Devi ")).toBe("Ren\u00e9e Devi");
  });
});

describe("name messages", () => {
  it("reads on its own, names the part, and matches the English dictionary", () => {
    expect(nameMessage("first", "characters")).toBe("Use letters only for your name.");
    expect(nameMessage("first", "tooShort")).toBe("That doesn't look like a name. Please enter your real first name.");
    expect(nameMessage("last", "repeated")).toBe("That doesn't look like a name. Please enter your real last name.");
    expect(nameMessage("first", "tooLong")).toBe("Keep your name to 40 characters or fewer.");
    expect(en.intake.errors.nameLetters).toBe(NAME_MESSAGES.letters);
    expect(en.intake.errors.notFirstName).toBe(NAME_MESSAGES.notFirst);
    expect(en.intake.errors.notLastName).toBe(NAME_MESSAGES.notLast);
    expect(en.intake.errors.nameTooLong).toBe(NAME_MESSAGES.tooLong);
  });
});

describe("checkOwnName", () => {
  it("does not check a part sent back as it is stored", () => {
    expect(checkOwnName("first", "Kavya123", "Kavya123")).toEqual({ ok: true, value: "Kavya123" });
    expect(checkOwnName("first", " Kavya123 ", "Kavya123")).toEqual({ ok: true, value: " Kavya123 " });
  });

  it("checks a part that changed, or that is new", () => {
    expect(checkOwnName("first", "Kavya1234", "Kavya123")).toEqual({ ok: false, reason: "characters" });
    expect(checkOwnName("first", "test", undefined)).toEqual({ ok: false, reason: "placeholder" });
    expect(checkOwnName("last", "Rao ", undefined)).toEqual({ ok: true, value: "Rao" });
  });

  it("leaves an empty part to the caller, which knows whether it is required", () => {
    expect(checkOwnName("last", "", undefined)).toEqual({ ok: true, value: "" });
  });
});

describe("without Intl.Segmenter", () => {
  it("still loads, and counts length in code points", async () => {
    vi.resetModules();
    vi.stubGlobal("Intl", Object.create(Intl, { Segmenter: { value: undefined } }));
    try {
      const fallback = await import("./name");
      // Code points here: a Latin letter is one either way.
      expect(fallback.checkName("first", "Abcdefghij".repeat(4) + "k")).toEqual({ ok: false, reason: "tooLong" });
      expect(fallback.checkName("first", "Abcdefghij".repeat(4)).ok).toBe(true);
    } finally {
      vi.unstubAllGlobals();
      vi.resetModules();
    }
  });
});
