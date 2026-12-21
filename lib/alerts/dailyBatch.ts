import "server-only";
import type Anthropic from "@anthropic-ai/sdk";
import type { DateTime } from "luxon";
import type { SupabaseClient } from "@supabase/supabase-js";
import { anthropic, READING_MODEL } from "@/lib/anthropic";
import { trackUsage } from "@/lib/usage/record";
import { MORNING_WINDOW, NIGHT_WINDOW, type Slot } from "./slots";

/**
 * Daily readings written ahead at the Message Batches price (half a live
 * call), with the live call kept as the fallback (migration 0031).
 *
 * Each hourly run, in this order:
 * 1. `collectBatches` reads every batch that has ended, stores each answer on
 *    its row, and deletes the batch from Anthropic (batches are otherwise
 *    kept there for 29 days).
 * 2. When a slot falls due, `takeAhead` hands over its stored answer, if any.
 *    The reading is checked exactly like a live one. No answer yet, a failed
 *    one, or no row at all: the reading is written live, as before. Nobody's
 *    reading waits on a batch.
 * 3. `queueAhead` sends one batch with the readings whose window opens in the
 *    next {@link LEAD_HOURS} hours.
 *
 * Without the table every function quietly does nothing, so the job writes
 * every reading live, as it always has.
 */

/** How far ahead a reading is queued. Most batches end within an hour. */
export const LEAD_HOURS = 2;

/** Rows older than this are left over from someone who stopped; cleared. */
const STALE_HOURS = 36;

export type StoredRequest = {
  task: string;
  check: { recent?: string[]; tender?: boolean; secret?: string[] };
  /** The request without its messages, as sent. */
  base: Omit<Anthropic.MessageCreateParamsNonStreaming, "messages">;
};

type StoredResult = { ok: true; text: string } | { ok: false; reason: string };

type Row = {
  custom_id: string;
  batch_id: string;
  user_id: string;
  for_date: string;
  slot: Slot;
  finish: StoredRequest;
  result: StoredResult | null;
  created_at: string;
};

/** The batch request's id: alphanumeric, underscores, at most 64 characters. */
export function customIdFor(userId: string, forDate: string, slot: Slot): string {
  return `${userId.replace(/-/g, "")}_${forDate.replace(/-/g, "")}_${slot}`;
}

/**
 * The slot whose window opens within the next {@link LEAD_HOURS} hours of
 * this local time, and the local time it opens. Null when none does, or
 * when it is already open (then the live path has it).
 */
export function aheadSlot(nowLocal: DateTime): { slot: Slot; opens: DateTime } | null {
  for (let k = 1; k <= LEAD_HOURS; k++) {
    const at = nowLocal.plus({ hours: k }).startOf("hour");
    if (at.hour === MORNING_WINDOW.start) return { slot: "morning", opens: at };
    if (at.hour === NIGHT_WINDOW.start) return { slot: "night", opens: at };
  }
  return null;
}

function isMissing(error: { code?: string; message?: string } | null | undefined): boolean {
  if (!error) return false;
  return ["42P01", "PGRST205", "PGRST204", "42703"].includes(error.code ?? "") || /does not exist|schema cache/i.test(error.message ?? "");
}

/** Whether the table exists, checked once per run. */
export async function batchesAvailable(admin: SupabaseClient): Promise<boolean> {
  const { error } = await admin.from("daily_batch_items").select("custom_id").limit(1);
  if (error && !isMissing(error)) console.error("daily batches: check failed", error.message);
  return !error;
}

/** Already queued (or answered) for these days, as `${user}|${date}|${slot}`. */
export async function queuedKeys(admin: SupabaseClient): Promise<Set<string>> {
  const { data } = await admin.from("daily_batch_items").select("user_id, for_date, slot");
  return new Set(((data ?? []) as Pick<Row, "user_id" | "for_date" | "slot">[]).map((r) => `${r.user_id}|${r.for_date}|${r.slot}`));
}

/** Step 1: store the answers of every ended batch and delete the batch. */
export async function collectBatches(admin: SupabaseClient): Promise<{ collected: number }> {
  let collected = 0;
  const stale = new Date(Date.now() - STALE_HOURS * 3600_000).toISOString();
  await admin.from("daily_batch_items").delete().lt("created_at", stale);

  const { data, error } = await admin.from("daily_batch_items").select("batch_id, user_id, custom_id").is("result", null);
  if (error || !data?.length) return { collected };
  const owners = new Map((data as Pick<Row, "custom_id" | "user_id">[]).map((r) => [r.custom_id, r.user_id]));
  const batchIds = [...new Set((data as Pick<Row, "batch_id">[]).map((r) => r.batch_id))];

  for (const batchId of batchIds) {
    try {
      const batch = await anthropic().messages.batches.retrieve(batchId);
      if (batch.processing_status !== "ended") continue;
      for await (const item of await anthropic().messages.batches.results(batchId)) {
        const owner = owners.get(item.custom_id);
        let result: StoredResult;
        if (item.result.type === "succeeded") {
          const message = item.result.message;
          trackUsage({ userId: owner, kind: "daily", model: message.model || READING_MODEL, usage: message.usage, batch: true });
          const text = message.content
            .filter((b): b is Anthropic.TextBlock => b.type === "text")
            .map((b) => b.text)
            .join("");
          result = message.stop_reason === "end_turn" && text ? { ok: true, text } : { ok: false, reason: `stopped: ${message.stop_reason}` };
        } else {
          result = { ok: false, reason: item.result.type };
        }
        // A row taken live while the batch ran is gone: its answer is dropped.
        await admin.from("daily_batch_items").update({ result }).eq("custom_id", item.custom_id);
        collected += 1;
      }
      // Read once and stored: nothing needs to stay at Anthropic.
      await anthropic().messages.batches.delete(batchId).catch((err: unknown) => console.error("daily batches: delete failed", batchId, err));
    } catch (err) {
      console.error("daily batches: collect failed", batchId, err);
    }
  }
  return { collected };
}

/**
 * Step 2: the stored answer for a slot that is due now, taken off its row.
 * Null means write it live: not queued, not back yet, or it failed.
 */
export async function takeAhead(
  admin: SupabaseClient,
  userId: string,
  forDate: string,
  slot: Slot,
): Promise<{ text: string; request: StoredRequest } | null> {
  const { data, error } = await admin
    .from("daily_batch_items")
    .select("custom_id, finish, result")
    .eq("user_id", userId)
    .eq("for_date", forDate)
    .eq("slot", slot)
    .maybeSingle();
  if (error || !data) return null;
  const row = data as Pick<Row, "custom_id" | "finish" | "result">;
  await admin.from("daily_batch_items").delete().eq("custom_id", row.custom_id);
  if (!row.result) {
    console.info(JSON.stringify({ event: "daily-batch-late", slot }));
    return null;
  }
  if (!row.result.ok) return null;
  return { text: row.result.text, request: row.finish };
}

export type AheadItem = { userId: string; forDate: string; slot: Slot; request: StoredRequest };

/** Step 3: one batch for every reading that opens soon. Returns how many were queued. */
export async function queueAhead(admin: SupabaseClient, items: AheadItem[]): Promise<number> {
  if (!items.length) return 0;
  const requests = items.map((item) => ({
    custom_id: customIdFor(item.userId, item.forDate, item.slot),
    params: { ...item.request.base, messages: [{ role: "user" as const, content: item.request.task }] },
  }));
  let batchId: string;
  try {
    batchId = (await anthropic().messages.batches.create({ requests })).id;
  } catch (err) {
    console.error("daily batches: create failed; these readings will be written live", err);
    return 0;
  }
  const { error } = await admin.from("daily_batch_items").insert(
    items.map((item, i) => ({
      custom_id: requests[i].custom_id,
      batch_id: batchId,
      user_id: item.userId,
      for_date: item.forDate,
      slot: item.slot,
      finish: item.request,
    })),
  );
  if (error) {
    // Nothing would ever read the answers: stop the batch rather than pay for it.
    console.error("daily batches: rows not stored; cancelling", error.message);
    await anthropic().messages.batches.cancel(batchId).catch(() => undefined);
    return 0;
  }
  return items.length;
}
