import { describe, it, expect, vi, beforeAll, beforeEach, afterEach } from "vitest";
import { fakeDb, type Call } from "@/lib/facts/testDb";
import { resetAnswersForTests } from "@/lib/usage/dedupe";
import { computeChartPair } from "@/lib/data/computeForTests";

/**
 * The reader's region decides how the model writes dates: only the volatile
 * "today" block changes; the cached chart block and the tools stay the same
 * bytes whatever the region.
 */

const ME = "11111111-1111-4111-8111-111111111111";

const h = vi.hoisted(() => ({ stream: vi.fn(), chart: {} as unknown }));

vi.mock("next/server", () => ({ after: () => {} }));
vi.mock("@/lib/supabase/route", () => ({
  createRouteSupabase: vi.fn(async () => {
    const { db } = fakeDb((call: Call) => {
      if (call.table === "birth_profiles") {
        return { data: { user_id: ME, first_name: "Asha", last_name: "Rao", birth_date: "1999-03-14", birth_time: "06:30:00", place_name: "Ahmedabad", lat: 23.02, lng: 72.57, timezone: "Asia/Kolkata", chart: h.chart } };
      }
      return { data: [] };
    });
    return Object.assign(db as object, { auth: { getUser: async () => ({ data: { user: { id: ME } } }) } });
  }),
}));
vi.mock("@/lib/data/birthProfile", async (orig) => ({ ...(await orig<object>()), ensureCurrentChart: async (p: unknown) => p }));
vi.mock("@/lib/billing/consent", () => ({ requireConsent: async () => null }));
vi.mock("@/lib/usage/limits", () => ({ guardUsage: async () => ({ block: null, language: "english" }), limitResponse: () => new Response("limit", { status: 429 }) }));
vi.mock("@/lib/guard/flags", () => ({ recordFlag: async () => {} }));
vi.mock("@/lib/usage/record", async (orig) => ({ ...(await orig<object>()), recordUsage: async () => {} }));
vi.mock("@/lib/memory/extract", () => ({ rememberTurn: async () => {} }));
vi.mock("@/lib/timeline/load", () => ({ loadTimeline: async () => null }));
vi.mock("@/lib/data/chat", () => ({
  pinMemory: async (_id: string, fresh: string) => fresh,
  getOrCreateConversation: async () => "conv-1",
  getConversationPerson: async () => null,
  setConversationPerson: async () => {},
  appendMessage: async () => {},
  getMessages: async () => [],
}));
vi.mock("@/lib/anthropic", () => ({
  anthropic: () => ({ messages: { stream: h.stream, create: vi.fn() } }),
  READING_MODEL: "claude-sonnet-5-5",
  DEEP_READING_MODEL: "claude-opus-5-5",
  supportsAdaptiveThinking: () => true,
  READING_EFFORT: {}, DEEP_EFFORT: {}, LOW_EFFORT: {},
}));

import { POST } from "./route";

const says = (text: string) => ({
  async *[Symbol.asyncIterator]() { yield { type: "content_block_delta", delta: { type: "text_delta", text } }; },
  finalMessage: async () => ({ usage: { input_tokens: 1, output_tokens: 1 }, stop_reason: "end_turn", content: [{ type: "text", text }] }),
});

type Sent = { system: { text: string }[]; tools: unknown };

/** One reading, asked from `region` (or with no header); what was sent to the model. */
async function sent(region: string | null, tradition = "vedic"): Promise<Sent> {
  h.stream.mockReset();
  h.stream.mockImplementationOnce(() => says("ok"));
  resetAnswersForTests();
  const headers: Record<string, string> = region ? { "x-vercel-ip-country": region } : {};
  const res = await POST(new Request("https://x/api/chat", { method: "POST", headers, body: JSON.stringify({ tradition, conversationId: "c", message: `when? ${region} ${tradition}` }) }));
  await res.text();
  return h.stream.mock.calls[0][0] as Sent;
}
const today = (s: Sent) => s.system.at(-1)!.text;

let spies: ReturnType<typeof vi.spyOn>[];
beforeAll(async () => {
  h.chart = await computeChartPair();
});
beforeEach(() => {
  // 06:30 UTC on Friday 18 December 2026 is midday in the profile's zone (India).
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date("2026-12-18T06:30:00Z"));
  spies = [vi.spyOn(console, "log"), vi.spyOn(console, "error")].map((s) => s.mockImplementation(() => {}));
});
afterEach(() => {
  vi.useRealTimers();
  spies.forEach((s) => s.mockRestore());
});

describe("the chat's dates follow the reader's region", () => {
  it("writes month first for the United States", async () => {
    const t = today(await sent("US"));
    expect(t).toContain("Today is Friday, December 18, 2026, afternoon in Asia/Kolkata.");
    expect(t).toContain("When you write a date in English, put the month first, as in December 18, 2026.");
    expect(t).not.toContain("the day first");
  });

  it("writes day first for India, Britain and an unknown region", async () => {
    for (const region of ["IN", "GB", null, "usa", "CN", "BR", "KR"]) {
      const t = today(await sent(region));
      expect(t, String(region)).toContain("Today is Friday, 18 December 2026, afternoon in Asia/Kolkata.");
      expect(t, String(region)).toContain("When you write a date in English, put the day first, as in 18 December 2026.");
      expect(t, String(region)).not.toContain("the month first");
    }
  });

  it("leaves the cached chart block and the tools byte-identical", async () => {
    for (const tradition of ["vedic", "western", "numerology"]) {
      const none = await sent(null, tradition);
      for (const region of ["US", "IN", "CN"]) {
        const got = await sent(region, tradition);
        expect(got.system[0].text, `${region} ${tradition}`).toBe(none.system[0].text);
        expect(got.system[0].text).not.toContain("When you write a date");
        expect(JSON.stringify(got.tools), `${region} ${tradition}`).toBe(JSON.stringify(none.tools));
      }
      const us = await sent("US", tradition);
      expect(today(us)).not.toBe(today(none));
    }
  });
});
