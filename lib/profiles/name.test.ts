import { describe, it, expect } from "vitest";
import { checkName, checkOwnName, NAME_MESSAGES, nameMessage, normaliseName, PLACEHOLDER_NAMES, type NamePart } from "./name";
import { en } from "@/lib/i18n/en";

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

  it("allows exactly 40 characters", () => {
    expect(checkName("first", "Abcdefghij".repeat(4)).ok).toBe(true);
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
