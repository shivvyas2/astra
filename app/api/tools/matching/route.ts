import { parseBirthFields } from "@/lib/profiles/birth";
import { freeMatching } from "@/lib/tools/compute";
import { toolsAllowed, visitorOf } from "@/lib/tools/limit";

export const runtime = "nodejs";

/** Free kundli matching. No account, and nothing about either person is kept. */
export async function POST(request: Request) {
  if (!toolsAllowed(visitorOf(request))) return Response.json({ error: "busy" }, { status: 429 });
  const body = (await request.json().catch(() => null)) as { a?: Record<string, unknown>; b?: Record<string, unknown> } | null;
  const a = body?.a ? parseBirthFields(body.a, { requireLastName: false }) : null;
  const b = body?.b ? parseBirthFields(body.b, { requireLastName: false }) : null;
  if (!a?.ok || !b?.ok) return Response.json({ error: "details" }, { status: 400 });
  try {
    const r = await freeMatching(a.value, b.value);
    // The reading prompt is for signed-in readings only.
    return Response.json({ ...r, askPrompt: "" }, { headers: { "cache-control": "no-store" } });
  } catch (err) {
    console.error("free matching failed", err);
    return Response.json({ error: "failed" }, { status: 500 });
  }
}
