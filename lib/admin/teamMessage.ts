import type { SupabaseClient } from "@supabase/supabase-js";
import { asksForReview } from "./reviewAsk";

/**
 * A note one person on the team writes to one user. It lands in their Alerts
 * (web and iPhone) with a notification, always under the same title, so it is
 * never mistaken for something Astrya's AI said. It is not put in a chat: the
 * model would later read it back as its own words.
 */
export const TEAM_KIND = "team";
export const TEAM_TITLE = "From the Astrya team";
export const TEAM_MAX = 1000;
const PREVIEW = 140;

export type TeamMessage = { id: string; detail: string; created_at: string; read_at: string | null };

/** The text to send, or null when it is empty or too long. One line break becomes a paragraph, as typed. */
export function parseTeamMessage(v: unknown): string | null {
  if (typeof v !== "string") return null;
  const text = v.replace(/\r/g, "").trim().replace(/\s*\n\s*/g, "\n\n");
  return text && text.length <= TEAM_MAX ? text : null;
}

/** A note as read: a link shows its words, not its address. */
export const plainNote = (text: string) => text.replace(/\[([^\]]+)\]\([^)\s]+\)/g, "$1");

/** What the lock screen and the list show. */
export function teamPreview(text: string): string {
  const line = plainNote(text).replace(/\s+/g, " ").trim();
  return line.length <= PREVIEW ? line : `${line.slice(0, PREVIEW - 1).trimEnd()}…`;
}

/**
 * Saves the note, then notifies. Returns how many devices were reached,
 * "quiet" for a review request (saved, never notified), or null when it was
 * not saved. A failed notification does not lose the note.
 */
export async function sendTeamMessage(
  db: SupabaseClient,
  userId: string,
  text: string,
  push: (p: { title: string; body: string; alertId: string; kind: "alert"; threadId: string }) => Promise<number>,
): Promise<number | "quiet" | null> {
  const body = teamPreview(text);
  const { data, error } = await db
    .from("alerts")
    .insert({ user_id: userId, severity: "info", kinds: [TEAM_KIND], title: TEAM_TITLE, body, detail: text })
    .select("id")
    .single();
  if (error || !data) {
    console.error("team message: not saved", error?.message);
    return null;
  }
  if (asksForReview(text)) return "quiet";
  try {
    return await push({ title: TEAM_TITLE, body, alertId: String(data.id), kind: "alert", threadId: "sanchara-team" });
  } catch (err) {
    console.error("team message: saved, but the notification failed", err);
    return 0;
  }
}

/** The latest notes to one person, newest first. */
export async function teamMessages(db: SupabaseClient, userId: string): Promise<TeamMessage[]> {
  const { data, error } = await db
    .from("alerts")
    .select("id, detail, created_at, read_at")
    .eq("user_id", userId)
    .contains("kinds", [TEAM_KIND])
    .order("created_at", { ascending: false })
    .limit(10);
  if (error) console.error("team messages: could not load", error.message);
  return (data ?? []) as TeamMessage[];
}
