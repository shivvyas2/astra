import "server-only";
import { createAdminSupabase } from "@/lib/supabase/admin";
import { isMissingRelation } from "@/lib/usage/record";
import { LOCALES, type Locale } from "@/lib/i18n/config";
import { isCopyKey, type Copy } from "./copy";

/** How long one server instance keeps the wording before reading it again. */
const FRESH_MS = 60_000;
const cache = new Map<Locale, { at: number; copy: Copy }>();

/**
 * The lines an admin has changed for one language. Never throws: before the
 * migration, or if the read fails, the card simply uses its built-in words.
 */
export async function readCopy(locale: Locale): Promise<Copy> {
  const hit = cache.get(locale);
  if (hit && Date.now() - hit.at < FRESH_MS) return hit.copy;
  let copy: Copy = {};
  try {
    const { data, error } = await createAdminSupabase().from("sponsor_copy").select("key, value").eq("locale", locale);
    if (error) {
      if (!isMissingRelation(error)) console.error("sponsor wording not read", error);
    } else {
      copy = Object.fromEntries((data ?? []).filter((row) => isCopyKey(row.key) && typeof row.value === "string").map((row) => [row.key as string, row.value as string]));
    }
  } catch {
    copy = {};
  }
  cache.set(locale, { at: Date.now(), copy });
  return copy;
}

/** Forget what this instance remembers, after a save. */
export function forgetCopy() {
  cache.clear();
}

/** Every changed line in every language, for the dashboard. `ready` is false before the migration. */
export async function allCopy(db: ReturnType<typeof createAdminSupabase>): Promise<{ copy: Record<Locale, Copy>; ready: boolean }> {
  const copy = Object.fromEntries(LOCALES.map((l) => [l, {}])) as Record<Locale, Copy>;
  const { data, error } = await db.from("sponsor_copy").select("locale, key, value");
  if (error) return { copy, ready: !isMissingRelation(error) };
  for (const row of data ?? []) {
    if ((LOCALES as readonly string[]).includes(row.locale) && isCopyKey(row.key)) copy[row.locale as Locale][row.key] = row.value;
  }
  return { copy, ready: true };
}
