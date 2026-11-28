import { createRouteSupabase } from "@/lib/supabase/route";
import { isPlacement, shopUrl, SPONSOR } from "@/lib/sponsor/brand";
import { recordSponsor } from "@/lib/sponsor/store";
import { campaignById } from "@/lib/sponsor/campaigns";

/** A tap on the web: counted, then on to the shop with the code applied. */
export async function GET(request: Request, { params }: { params: Promise<{ brand: string }> }) {
  if ((await params).brand !== SPONSOR.id) return new Response("Not found", { status: 404 });
  const q = new URL(request.url).searchParams;
  const placement = isPlacement(q.get("at")) ? q.get("at")! : "tool";
  // A dashboard card: only to the link saved with it, never one from the URL.
  const pc = q.get("p") ?? "";
  if (pc.startsWith("c:")) {
    const c = await campaignById(pc.slice(2));
    if (!c) return Response.redirect(SPONSOR.site, 302);
    const db = await createRouteSupabase(request);
    const { data: { user } } = await db.auth.getUser();
    await recordSponsor({ kind: "click", placement, product: pc.slice(0, 40), userId: user?.id ?? null, country: request.headers.get("x-vercel-ip-country") });
    return Response.redirect(c.link, 302);
  }
  const product = SPONSOR.products.find((p) => p.id === q.get("p")) ?? null;
  const credit = q.get("p") === "site";
  const db = await createRouteSupabase(request);
  const { data: { user } } = await db.auth.getUser();
  await recordSponsor({ kind: "click", placement, product: credit ? "site" : product?.id ?? null, userId: user?.id ?? null, country: request.headers.get("x-vercel-ip-country") });
  return Response.redirect(credit ? `${SPONSOR.site}?utm_source=astrya&utm_medium=app&utm_campaign=sponsor&utm_content=${placement}` : shopUrl(product, placement), 302);
}
