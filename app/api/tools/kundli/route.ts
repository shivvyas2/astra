import { parseBirthFields } from "@/lib/profiles/birth";
import { freeKundli } from "@/lib/tools/compute";
import { toolsAllowed, visitorOf } from "@/lib/tools/limit";

export const runtime = "nodejs";

/** The free kundli. No account, and nothing about the person is kept. */
export async function POST(request: Request) {
  if (!toolsAllowed(visitorOf(request))) return Response.json({ error: "busy" }, { status: 429 });
  const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
  const parsed = body ? parseBirthFields(body, { requireLastName: false }) : null;
  if (!parsed?.ok) return Response.json({ error: "details" }, { status: 400 });
  try {
    return Response.json(await freeKundli(parsed.value), { headers: { "cache-control": "no-store" } });
  } catch (err) {
    console.error("free kundli failed", err);
    return Response.json({ error: "failed" }, { status: 500 });
  }
}
