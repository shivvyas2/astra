import { createRouteSupabase } from "@/lib/supabase/route";
import { isPlacement } from "@/lib/sponsor/brand";
import { RATINGS, recordSponsor, type Rating } from "@/lib/sponsor/store";

/** What someone thinks of the card, or "hide it for a week". Signed in only. */
export async function POST(request: Request) {
  const db = await createRouteSupabase(request);
  const { data: { user } } = await db.auth.getUser();
  if (!user) return Response.json({ error: "unauthorized" }, { status: 401 });
  const body = (await request.json().catch(() => null)) as { placement?: string; rating?: string; hide?: boolean } | null;
  if (!isPlacement(body?.placement)) return Response.json({ error: "placement" }, { status: 400 });
  const country = request.headers.get("x-vercel-ip-country");
  if (body?.hide) {
    await recordSponsor({ kind: "hide", placement: body.placement!, userId: user.id, country });
    return Response.json({ ok: true });
  }
  if (!RATINGS.includes(body?.rating as Rating)) return Response.json({ error: "rating" }, { status: 400 });
  await recordSponsor({ kind: "feedback", placement: body!.placement!, rating: body!.rating as Rating, userId: user.id, country });
  return Response.json({ ok: true });
}
