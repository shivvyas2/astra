import { afterEach, describe, expect, it, vi } from "vitest";
import { REVIEW_LANGUAGES, reviewDraft } from "./reviewAsk";
import { parseTeamMessage, sendTeamMessage, TEAM_MAX, teamPreview } from "./teamMessage";

function fakeDb(error: { message: string } | null = null) {
  const inserted: Record<string, unknown>[] = [];
  const db = {
    from: (table: string) => ({
      insert: (row: Record<string, unknown>) => {
        inserted.push({ table, ...row });
        return { select: () => ({ single: async () => (error ? { data: null, error } : { data: { id: "a1" }, error: null }) }) };
      },
    }),
  };
  return { db: db as never, inserted };
}

afterEach(() => vi.restoreAllMocks());

describe("a note from the team", () => {
  it("keeps the line breaks that were typed, as paragraphs", () => {
    expect(parseTeamMessage("  Hello\r\nIt is fixed.\n\n\nThanks ")).toBe("Hello\n\nIt is fixed.\n\nThanks");
  });
  it("refuses nothing, too much, and what is not text", () => {
    for (const v of ["", " \n ", null, "x".repeat(TEAM_MAX + 1)]) expect(parseTeamMessage(v)).toBeNull();
  });
  it("previews one short line", () => {
    expect(teamPreview("Hello\n\nthere")).toBe("Hello there");
    expect(teamPreview("x".repeat(300))).toHaveLength(140);
  });
  it("is saved for that person under the team's name, then notified", async () => {
    const { db, inserted } = fakeDb();
    const push = vi.fn(async () => 2);
    expect(await sendTeamMessage(db, "u1", "Your chart is fixed.", push)).toBe(2);
    expect(inserted).toEqual([{ table: "alerts", user_id: "u1", severity: "info", kinds: ["team"], title: "From the Astrya team", body: "Your chart is fixed.", detail: "Your chart is fixed." }]);
    expect(push).toHaveBeenCalledWith({ title: "From the Astrya team", body: "Your chart is fixed.", alertId: "a1", kind: "alert", threadId: "sanchara-team" });
  });
  it("saves a review request in every language, but never notifies about it", async () => {
    for (const { key } of REVIEW_LANGUAGES) {
      const text = parseTeamMessage(reviewDraft(key, "Mira", "help@example.com"))!;
      expect(text).toContain("Mira");
      expect(teamPreview(text)).not.toContain("http");
      const { db, inserted } = fakeDb();
      const push = vi.fn(async () => 1);
      expect(await sendTeamMessage(db, "u1", text, push)).toBe("quiet");
      expect(inserted).toHaveLength(1);
      expect(push).not.toHaveBeenCalled();
    }
    expect(reviewDraft("en", "", "help@example.com")).toMatch(/^Hi,/);
  });
  it("does not notify about a note that was not saved", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    const push = vi.fn(async () => 1);
    expect(await sendTeamMessage(fakeDb({ message: "down" }).db, "u1", "Hi", push)).toBeNull();
    expect(push).not.toHaveBeenCalled();
  });
  it("counts a note as sent to no device when only the notification fails", async () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    expect(await sendTeamMessage(fakeDb().db, "u1", "Hi", async () => { throw new Error("apns"); })).toBe(0);
  });
});
