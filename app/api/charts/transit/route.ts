import { createRouteSupabase } from "@/lib/supabase/route";
import { transitAt } from "@/lib/astrology/transits";

export const runtime = "nodejs";

const EARLIEST = Date.UTC(1900, 0, 1, 0, 0, 0);
const LATEST = Date.UTC(2100, 11, 31, 23, 59, 59);

/** Where the planets stand at a chosen moment, for the charts screen's date picker. */
export async function GET(request: Request) {
  const supabase = await createRouteSupabase(request);
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return new Response("Unauthorized", { status: 401 });

  const raw = new URL(request.url).searchParams.get("at");
  const at = raw ? new Date(raw) : null;
  if (!at || Number.isNaN(at.getTime()) || at.getTime() < EARLIEST || at.getTime() > LATEST) {
    return Response.json({ error: "That date could not be read." }, { status: 400 });
  }

  try {
    const sky = await transitAt(at);
    return Response.json(sky, { headers: { "Cache-Control": "private, max-age=3600" } });
  } catch (err) {
    console.error("transit error", err);
    return Response.json({ error: "Charts could not be worked out. Try again." }, { status: 500 });
  }
}
