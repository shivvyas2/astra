import { describe, expect, it } from "vitest";
import { LOCALES } from "@/lib/i18n/config";
import { RELEASES, WEB_START, releasedVersions } from "./releases";

describe("releases", () => {
  it("has every version in every language, with no empty or em-dashed note", () => {
    for (const r of [...RELEASES, { ...WEB_START, version: "web" }]) {
      const counts = LOCALES.map((l) => r.notes[l].length);
      expect(new Set(counts).size, `${r.version} has a different number of notes per language`).toBe(1);
      for (const l of LOCALES) {
        expect(r.headline[l].trim(), `${r.version} ${l} headline`).toBeTruthy();
        expect(r.headline[l], `${r.version} ${l} headline`).not.toContain("—");
        for (const n of r.notes[l]) {
          expect(n.title.trim() && n.body.trim(), `${r.version} ${l}`).toBeTruthy();
          expect(`${n.title} ${n.body}`, `${r.version} ${l}`).not.toContain("—");
        }
      }
    }
  });

  it("lists versions once, newest first, with release months as YYYY-MM", () => {
    expect(new Set(RELEASES.map((r) => r.version)).size).toBe(RELEASES.length);
    const months = [...releasedVersions().map((r) => r.released!), WEB_START.released];
    for (const m of months) expect(m).toMatch(/^\d{4}-(0[1-9]|1[0-2])$/);
    expect([...months].sort().reverse()).toEqual(months);
  });

  it("keeps versions that are not on the App Store off the page", () => {
    const headline = { en: "", hi: "", gu: "" };
    const shown = releasedVersions([
      { version: "2.0", headline, notes: { en: [], hi: [], gu: [] } },
      { version: "1.9", released: "2027-01", headline, notes: { en: [], hi: [], gu: [] } },
    ]);
    expect(shown.map((r) => r.version)).toEqual(["1.9"]);
  });
});
