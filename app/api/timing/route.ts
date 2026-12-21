import { createRouteSupabase } from "@/lib/supabase/route";
import { loadTiming } from "@/lib/timing/load";
import { englishForRegion } from "@/lib/i18n/config";
import { regionFromHeaders } from "@/lib/i18n/region";
import { engineText } from "@/lib/i18n/astro";

export const runtime = "nodejs";

/**
 * Key dates: the timing engine's windows for the next twelve months, computed
 * from the caller's chart. Nothing here goes to a model, so no AI consent is
 * needed. 404 before intake.
 */
export async function GET(request: Request) {
  const supabase = await createRouteSupabase(request);
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return new Response("Unauthorized", { status: 401 });
  const timing = await loadTiming(supabase);
  if (!timing) return Response.json({ error: "No chart yet" }, { status: 404 });
  // The app shows each event's English title and detail as sent: their dates
  // follow the reader's region, and stay the engine's when it is unknown.
  const regionTag = englishForRegion(regionFromHeaders(request.headers).region);
  const events = regionTag ? timing.events.map((e) => ({ ...e, ...engineText(regionTag, e) })) : timing.events;
  return Response.json({ ...timing, events }, { headers: { "cache-control": "private, max-age=3600" } });
}
