import "server-only";
import { redirect } from "next/navigation";
import { createServerSupabase } from "@/lib/supabase/server";

/**
 * For every signed-in page that means nothing without a chart: someone who
 * has not entered birth details goes there first. A failed read lets the page
 * through rather than sending someone with a chart to fill it in again.
 */
export async function requireBirthProfile(): Promise<{ timezone: string | null } | null> {
  const db = await createServerSupabase();
  const { data, error } = await db.from("birth_profiles").select("user_id, timezone").not("chart", "is", null).maybeSingle();
  if (error) {
    console.error("birth profile check failed", error);
    return null;
  }
  if (!data) redirect("/app/intake");
  // Their birthplace's zone, for a page that shows a moment (the Today page).
  const timezone = (data as { timezone?: unknown }).timezone;
  return { timezone: typeof timezone === "string" ? timezone : null };
}
