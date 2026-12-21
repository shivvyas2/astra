import { describe, expect, it } from "vitest";
import { namePart, personOf, safeAvatarUrl } from "./person";

describe("safeAvatarUrl", () => {
  it("keeps an https address and nothing else", () => {
    const url = "https://project.supabase.co/storage/v1/object/public/avatars/u1/avatar.png?v=1";
    expect(safeAvatarUrl(url)).toBe(url);
    expect(safeAvatarUrl("http://project.supabase.co/a.png")).toBeNull();
    expect(safeAvatarUrl("javascript:alert(1)")).toBeNull();
    expect(safeAvatarUrl("data:image/png;base64,AAAA")).toBeNull();
    expect(safeAvatarUrl("//project.supabase.co/a.png")).toBeNull();
    expect(safeAvatarUrl("HTTPS://project.supabase.co/a.png")).toBeNull();
    expect(safeAvatarUrl("https://")).toBeNull();
    expect(safeAvatarUrl("")).toBeNull();
    expect(safeAvatarUrl("   ")).toBeNull();
    expect(safeAvatarUrl(null)).toBeNull();
    expect(safeAvatarUrl(undefined)).toBeNull();
    expect(safeAvatarUrl(42)).toBeNull();
  });
});

describe("personOf", () => {
  it("carries both names, the joined name and the picture", () => {
    expect(personOf({ first_name: "Asha", last_name: "Rao", avatar_url: "https://x.example/a.png" })).toEqual({
      name: "Asha Rao",
      firstName: "Asha",
      lastName: "Rao",
      avatarUrl: "https://x.example/a.png",
    });
  });
  it("shows what is stored: one word, empty, other scripts, null", () => {
    expect(personOf({ first_name: "Ravi", last_name: "" })).toEqual({ name: "Ravi", firstName: "Ravi", lastName: "", avatarUrl: null });
    expect(personOf({ first_name: "આશા", last_name: "રાવ" })).toMatchObject({ name: "આશા રાવ", firstName: "આશા", lastName: "રાવ" });
    expect(personOf({ first_name: "आशा", last_name: null })).toMatchObject({ name: "आशा", lastName: "" });
    expect(personOf({ first_name: null, last_name: "Mehta" })).toMatchObject({ name: "Mehta", firstName: "" });
  });
  it("is empty for no profile, and drops a picture that is not https", () => {
    expect(personOf(undefined)).toEqual({ name: "", firstName: "", lastName: "", avatarUrl: null });
    expect(personOf({ first_name: "Asha", avatar_url: "http://x.example/a.png" }).avatarUrl).toBeNull();
  });
});

describe("namePart", () => {
  it("is the name, or (none) in the muted style when a part is missing", () => {
    expect(namePart("Asha", true)).toEqual({ text: "Asha", muted: false });
    expect(namePart("", true)).toEqual({ text: "(none)", muted: true });
    expect(namePart("  ", true)).toEqual({ text: "(none)", muted: true });
  });
  it("keeps (no profile yet) for a person with no profile row", () => {
    expect(namePart("", false)).toEqual({ text: "(no profile yet)", muted: true });
  });
});
