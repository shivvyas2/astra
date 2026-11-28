import { createRouteSupabase } from "@/lib/supabase/route";
import { isPlacement } from "@/lib/sponsor/brand";
import { recordSponsor } from "@/lib/sponsor/store";

/** A tap, from the iPhone, which then opens the shop itself. */
export async function POST(request: Request) {
  const body = (await request.json().catch(() => null)) as { placement?: string; product?: string } | null;
  if (!isPlacement(body?.placement)) return Response.json({ error: "placement" }, { status: 400 });
  const db = await createRouteSupabase(request);
  const { data: { user } } = await db.auth.getUser();
  await recordSponsor({ kind: "click", placement: body!.placement!, product: body?.product?.slice(0, 40) ?? null, userId: user?.id ?? null, country: request.headers.get("x-vercel-ip-country") });
  return Response.json({ ok: true });
}
