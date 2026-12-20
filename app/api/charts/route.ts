import { createRouteSupabase } from "@/lib/supabase/route";
import { getBirthProfile } from "@/lib/data/birthProfile";
import { buildChartSet } from "@/lib/charts/set";
import type { Chart } from "@/lib/astrology/types";

export const runtime = "nodejs";

/**
 * Every chart for the signed-in person: the birth chart, the divisional
 * charts, the chalit and the ashtakavarga. The stored chart holds both
 * traditions; the charts screen is Vedic, so the Vedic one is used whichever
 * the person reads in.
 */
export async function GET(request: Request) {
  const supabase = await createRouteSupabase(request);
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return new Response("Unauthorized", { status: 401 });

  // getBirthProfile upgrades a stale stored chart (ensureCurrentChart) before returning it.
  const profile = await getBirthProfile(supabase);
  const vedic = (profile?.chart as { vedic?: Chart } | null)?.vedic;
  if (!vedic) return Response.json({ error: "Complete your birth details first." }, { status: 400 });

  try {
    return Response.json(buildChartSet(vedic), { headers: { "Cache-Control": "private, no-store" } });
  } catch (err) {
    console.error("chart set error", err);
    return Response.json({ error: "Charts could not be worked out. Try again." }, { status: 500 });
  }
}
