import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { namePart, personOf, safeAvatarUrl } from "./person";

const OWN = "https://project.supabase.co/storage/v1/object/public/avatars/u1/avatar.png?v=1";

beforeEach(() => vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "https://project.supabase.co"));
afterEach(() => vi.unstubAllEnvs());

describe("safeAvatarUrl", () => {
  it("keeps the project's own public storage URL, query included", () => {
    expect(safeAvatarUrl(OWN)).toBe(OWN);
    expect(safeAvatarUrl(`  ${OWN}  `)).toBe(OWN);
  });
  it("refuses a foreign https host", () => {
    expect(safeAvatarUrl("https://tracker.example/storage/v1/object/public/avatars/a.png")).toBeNull();
  });
  it("refuses the right host with another path", () => {
    expect(safeAvatarUrl("https://project.supabase.co/avatars/u1.png")).toBeNull();
    expect(safeAvatarUrl("https://project.supabase.co/storage/v1/object/sign/avatars/u1.png?token=x")).toBeNull();
    expect(safeAvatarUrl("https://project.supabase.co/storage/v1/object/public")).toBeNull();
  });
  it("refuses a look-alike host", () => {
    expect(safeAvatarUrl("https://project.supabase.co.evil.example/storage/v1/object/public/a.png")).toBeNull();
    expect(safeAvatarUrl("https://evilproject.supabase.co/storage/v1/object/public/a.png")).toBeNull();
    expect(safeAvatarUrl("https://project.supabase.co:8443/storage/v1/object/public/a.png")).toBeNull();
  });
  it("refuses credentials in the URL", () => {
    expect(safeAvatarUrl("https://user@project.supabase.co/storage/v1/object/public/a.png")).toBeNull();
    expect(safeAvatarUrl("https://project.supabase.co@tracker.example/storage/v1/object/public/a.png")).toBeNull();
    expect(safeAvatarUrl("https://user:pw@project.supabase.co/storage/v1/object/public/a.png")).toBeNull();
  });
  it("refuses anything that is not https, or not a URL", () => {
    expect(safeAvatarUrl(OWN.replace("https", "http"))).toBeNull();
    expect(safeAvatarUrl("javascript:alert(1)")).toBeNull();
    expect(safeAvatarUrl("data:image/png;base64,AAAA")).toBeNull();
    expect(safeAvatarUrl("//project.supabase.co/storage/v1/object/public/a.png")).toBeNull();
    for (const v of ["", "   ", "https://", "nonsense", null, undefined, 42]) expect(safeAvatarUrl(v)).toBeNull();
  });
  it("refuses everything when the project URL is not known", () => {
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "");
    expect(safeAvatarUrl(OWN)).toBeNull();
    vi.stubEnv("NEXT_PUBLIC_SUPABASE_URL", "http://project.supabase.co");
    expect(safeAvatarUrl(OWN.replace("https", "http"))).toBeNull();
  });
});

describe("personOf", () => {
  it("carries both names, the joined name and the picture", () => {
    expect(personOf({ first_name: "Asha", last_name: "Rao", avatar_url: OWN })).toEqual({
      name: "Asha Rao",
      firstName: "Asha",
      lastName: "Rao",
      hasProfile: true,
      avatarUrl: OWN,
    });
  });
  it("shows what is stored: one word, empty, other scripts, null", () => {
    expect(personOf({ first_name: "Ravi", last_name: "" })).toEqual({ name: "Ravi", firstName: "Ravi", lastName: "", hasProfile: true, avatarUrl: null });
    expect(personOf({ first_name: "આશા", last_name: "રાવ" })).toMatchObject({ name: "આશા રાવ", firstName: "આશા", lastName: "રાવ" });
    expect(personOf({ first_name: "आशा", last_name: null })).toMatchObject({ name: "आशा", lastName: "" });
    expect(personOf({ first_name: null, last_name: "Mehta" })).toMatchObject({ name: "Mehta", firstName: "" });
  });
  it("a profile row with both names empty is still a profile", () => {
    expect(personOf({ first_name: "", last_name: "" })).toEqual({ name: "", firstName: "", lastName: "", hasProfile: true, avatarUrl: null });
  });
  it("is empty for no profile, and drops a picture that is not the project's own", () => {
    expect(personOf(undefined)).toEqual({ name: "", firstName: "", lastName: "", hasProfile: false, avatarUrl: null });
    expect(personOf(null).hasProfile).toBe(false);
    expect(personOf({ first_name: "Asha", avatar_url: "https://tracker.example/a.png" }).avatarUrl).toBeNull();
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
