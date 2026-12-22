import { describe, expect, it } from "vitest";
import { RELEASES, WEB_START, releasedVersions } from "./releases";

describe("releases", () => {
  it("has a headline and notes for every version, with no empty or em-dashed text", () => {
    for (const r of [...RELEASES, { ...WEB_START, version: "web" }]) {
      expect(r.notes.length, r.version).toBeGreaterThan(0);
      for (const text of [r.headline, ...r.notes.flatMap((n) => [n.title, n.body])]) {
        expect(text.trim(), r.version).toBeTruthy();
        expect(text, r.version).not.toContain("—");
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
    const shown = releasedVersions([
      { version: "2.0", headline: "", notes: [] },
      { version: "1.9", released: "2027-01", headline: "", notes: [] },
    ]);
    expect(shown.map((r) => r.version)).toEqual(["1.9"]);
  });
});
