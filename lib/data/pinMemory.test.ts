import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/supabase/server", () => ({ createServerSupabase: async () => ({}) }));
const { pinMemory } = await import("./chat");
type Db = Parameters<typeof pinMemory>[2];

/** A conversations table with one row, enough for pinMemory's two calls. */
function db(snapshot: string | null, options: { error?: boolean } = {}) {
  const state = { snapshot, updates: 0 };
  const client = {
    from: () => ({
      select: () => ({ eq: () => ({ maybeSingle: async () => (options.error ? { data: null, error: { code: "42703" } } : { data: { memory_snapshot: state.snapshot }, error: null }) }) }),
      update: (row: { memory_snapshot: string }) => ({
        eq: async () => {
          state.updates += 1;
          state.snapshot = row.memory_snapshot;
          return { error: null };
        },
      }),
    }),
  };
  return { client: client as unknown as Db, state };
}

describe("pinMemory", () => {
  it("keeps the first turn's notes for the rest of the conversation", async () => {
    const { client, state } = db(null);
    expect(await pinMemory("c1", "notes on turn one", client)).toBe("notes on turn one");
    expect(await pinMemory("c1", "notes after the memory pass added a fact", client)).toBe("notes on turn one");
    expect(state.updates).toBe(1);
  });

  it("keeps an empty block empty, rather than filling it mid-conversation", async () => {
    const { client } = db("");
    expect(await pinMemory("c1", "a fact learned during this chat", client)).toBe("");
  });

  it("uses this turn's notes when the column is not there yet", async () => {
    const { client, state } = db(null, { error: true });
    expect(await pinMemory("c1", "fresh", client)).toBe("fresh");
    expect(state.updates).toBe(0);
  });

  it("never fails the reading when the database throws", async () => {
    const client = { from: () => { throw new Error("down"); } } as unknown as Db;
    vi.spyOn(console, "error").mockImplementation(() => undefined);
    expect(await pinMemory("c1", "fresh", client)).toBe("fresh");
  });
});
