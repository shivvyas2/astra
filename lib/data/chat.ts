import { createServerSupabase } from "@/lib/supabase/server";
import type { ChatMode } from "@/lib/astrology/types";
import type { Db } from "@/lib/supabase/route";

export async function getOrCreateConversation(
  args: {
    userId: string;
    conversationId?: string;
    tradition: ChatMode;
    title: string;
    /** The saved person a match reading is about. Ignored for an existing conversation. */
    personId?: string | null;
  },
  db?: Db,
): Promise<string> {
  const supabase = db ?? (await createServerSupabase());
  if (args.conversationId) {
    // Defense-in-depth on top of RLS: verify the conversation actually
    // belongs to this user before reusing it.
    const { data: existing } = await supabase
      .from("conversations")
      .select("id")
      .eq("id", args.conversationId)
      .eq("user_id", args.userId)
      .maybeSingle();
    if (!existing) throw new Error("Conversation not found");
    return existing.id as string;
  }
  const row: { user_id: string; tradition: ChatMode; title: string; person_id?: string } = {
    user_id: args.userId,
    tradition: args.tradition,
    title: args.title.slice(0, 80),
  };
  let { data, error } = await supabase
    .from("conversations")
    .insert(args.personId ? { ...row, person_id: args.personId } : row)
    .select("id")
    .single();
  // Before migration 0015 there is no person_id: start an ordinary reading.
  if (error && args.personId && isMissingPersonColumn(error)) {
    ({ data, error } = await supabase.from("conversations").insert({ user_id: row.user_id, tradition: row.tradition, title: row.title }).select("id").single());
  }
  if (error || !data) throw new Error(error?.message ?? "Conversation not created");
  return data.id as string;
}

/** The saved person a conversation is about, or null for an ordinary reading. */
export async function getConversationPerson(conversationId: string, db?: Db): Promise<string | null> {
  const supabase = db ?? (await createServerSupabase());
  const { data, error } = await supabase
    .from("conversations")
    .select("person_id")
    .eq("id", conversationId)
    .maybeSingle();
  if (error) {
    if (!isMissingPersonColumn(error)) console.error("conversation person read error", error);
    return null;
  }
  return ((data as { person_id?: string | null } | null)?.person_id) ?? null;
}

/** Makes a conversation about a saved person from here on. Losing it costs the follow-ups their second chart, not the reading. */
export async function setConversationPerson(
  args: { userId: string; conversationId: string; personId: string },
  db?: Db,
): Promise<void> {
  const supabase = db ?? (await createServerSupabase());
  const { error } = await supabase
    .from("conversations")
    .update({ person_id: args.personId })
    .eq("id", args.conversationId)
    .eq("user_id", args.userId);
  if (error && !isMissingPersonColumn(error)) console.error("conversation person write error", error);
}

/** Postgres's undefined column, or PostgREST's schema-cache miss: 0015 not applied. */
function isMissingPersonColumn(error: { code?: string; message?: string }): boolean {
  return error.code === "42703" || error.code === "PGRST204" || /person_id/.test(error.message ?? "");
}

export async function appendMessage(
  conversationId: string,
  role: "user" | "assistant",
  content: string,
  db?: Db,
) {
  const supabase = db ?? (await createServerSupabase());
  const { error } = await supabase.from("messages").insert({ conversation_id: conversationId, role, content });
  if (error) throw new Error(error.message);
}

export async function getMessages(conversationId: string, db?: Db) {
  const supabase = db ?? (await createServerSupabase());
  const { data } = await supabase
    .from("messages")
    .select("role, content, created_at")
    .eq("conversation_id", conversationId)
    .order("created_at", { ascending: true });
  return data ?? [];
}

export async function listConversations(db?: Db) {
  const supabase = db ?? (await createServerSupabase());
  const { data } = await supabase
    .from("conversations")
    .select("id, tradition, title, created_at")
    .order("created_at", { ascending: false });
  return data ?? [];
}

/**
 * The memory block this conversation reads from (migration 0030): the one it
 * started with. The block sits ahead of the history in the prompt, and the
 * memory pass after each reply can add a fact or prediction; rebuilt each
 * turn, it changed under the conversation and the cached history behind it
 * had to be written again. Anything learned during the conversation is in
 * its history already, so keeping the first block loses nothing.
 *
 * Returns `fresh` (and keeps it) when nothing is kept yet. Before the
 * migration, or if the read fails, it is `fresh` every turn, as it was.
 */
export async function pinMemory(conversationId: string, fresh: string, db: Db): Promise<string> {
  try {
    const { data, error } = await db.from("conversations").select("memory_snapshot").eq("id", conversationId).maybeSingle();
    if (error) return fresh;
    const kept = (data as { memory_snapshot?: string | null } | null)?.memory_snapshot;
    if (typeof kept === "string") return kept;
    await db.from("conversations").update({ memory_snapshot: fresh }).eq("id", conversationId);
  } catch (err) {
    // Only the cache is lost: this turn reads today's notes, as it used to.
    console.error("memory pin skipped", err);
  }
  return fresh;
}
