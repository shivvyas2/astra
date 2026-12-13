import { describe, expect, it, vi } from "vitest";
import type { User } from "@supabase/supabase-js";
import { reminderEmail, runSignupReminders, whoIsDue } from "./reminders";

const NOW = new Date("2026-12-13T12:00:00Z");
const hoursAgo = (h: number) => new Date(NOW.getTime() - h * 3600_000).toISOString();

function user(over: Partial<User> & { id: string }): User {
  return {
    email: `${over.id}@example.com`,
    created_at: hoursAgo(72),
    app_metadata: { provider: "email", providers: ["email"] },
    user_metadata: {},
    aud: "authenticated",
    ...over,
  } as User;
}

describe("whoIsDue", () => {
  it("picks unconfirmed email sign-ups older than the wait", () => {
    const due = whoIsDue([user({ id: "a" }), user({ id: "b", created_at: hoursAgo(10) })], new Set(), NOW, 48);
    expect(due.map((u) => u.id)).toEqual(["a"]);
  });

  it("with no wait, takes everyone unconfirmed", () => {
    expect(whoIsDue([user({ id: "b", created_at: hoursAgo(1) })], new Set(), NOW, 0)).toHaveLength(1);
  });

  it("leaves out the confirmed, the reminded, phone and Apple accounts, banned and test inboxes", () => {
    const users = [
      user({ id: "confirmed", email_confirmed_at: hoursAgo(70) }),
      user({ id: "reminded" }),
      user({ id: "phone", phone_confirmed_at: hoursAgo(70) }),
      user({ id: "apple", app_metadata: { provider: "apple", providers: ["apple"] } }),
      user({ id: "banned", banned_until: "2100-01-01T00:00:00Z" } as Partial<User> & { id: string }),
      user({ id: "t", email: "delivered+signup@resend.dev" }),
      user({ id: "noemail", email: undefined }),
    ];
    expect(whoIsDue(users, new Set(["reminded"]), NOW, 48)).toEqual([]);
  });
});

describe("reminderEmail", () => {
  it("links to sign-in and carries no code", () => {
    const m = reminderEmail();
    expect(m.html).toContain("https://astra.shivvyas.com/login");
    expect(m.text).toContain("https://astra.shivvyas.com/login");
    expect(m.html).not.toContain("{{");
  });
});

/** Just enough of the admin client for the run: two tables' rows and listUsers. */
function fakeDb(users: User[], reminded: string[] = [], missing = false) {
  const rows = new Set(reminded);
  return {
    rows,
    auth: { admin: { listUsers: async () => ({ data: { users }, error: null }) } },
    from: () => ({
      select: async () =>
        missing
          ? { data: null, error: { code: "PGRST205", message: "Could not find the table" } }
          : { data: [...rows].map((user_id) => ({ user_id })), error: null },
      insert: async ({ user_id }: { user_id: string }) => {
        if (rows.has(user_id)) return { error: { code: "23505" } };
        rows.add(user_id);
        return { error: null };
      },
      delete: () => ({ eq: async (_: string, id: string) => (rows.delete(id), { error: null }) }),
    }),
  };
}

describe("runSignupReminders", () => {
  it("sends once per person and records it", async () => {
    const db = fakeDb([user({ id: "a" }), user({ id: "b" })]);
    const send = vi.fn(async () => null);
    const first = await runSignupReminders(db as never, { minAgeHours: 48, send, now: NOW });
    expect(first).toMatchObject({ due: 2, sent: 2, failed: 0 });
    const again = await runSignupReminders(db as never, { minAgeHours: 48, send, now: NOW });
    expect(again).toMatchObject({ due: 0, sent: 0 });
    expect(send).toHaveBeenCalledTimes(2);
  });

  it("forgets a failed send so the next run tries again", async () => {
    const db = fakeDb([user({ id: "a" })]);
    const out = await runSignupReminders(db as never, { minAgeHours: 48, send: async () => "resend 500", now: NOW });
    expect(out).toMatchObject({ sent: 0, failed: 1 });
    expect(db.rows.has("a")).toBe(false);
  });

  it("a dry run sends nothing", async () => {
    const send = vi.fn(async () => null);
    const out = await runSignupReminders(fakeDb([user({ id: "a" })]) as never, { minAgeHours: 0, dryRun: true, listAddresses: true, send, now: NOW });
    expect(out).toMatchObject({ due: 1, sent: 0, dryRun: true, to: ["a@example.com"] });
    expect(send).not.toHaveBeenCalled();
  });

  it("does nothing before the migration", async () => {
    const send = vi.fn(async () => null);
    const out = await runSignupReminders(fakeDb([user({ id: "a" })], [], true) as never, { minAgeHours: 0, send, now: NOW });
    expect(out.available).toBe(false);
    expect(send).not.toHaveBeenCalled();
  });
});
