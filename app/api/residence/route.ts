import { createRouteSupabase } from "@/lib/supabase/route";
import { loadResidences, newestFirst, parseResidenceInput } from "@/lib/profiles/residence";

/**
 * Where the signed-in person lives (migration 0029), for the web profile and
 * the iPhone app (cookie or bearer token, RLS limits everything to their own
 * rows).
 *
 * GET    the places, newest (the current home) first.
 * POST   a new current home: { place_name, lat, lng, timezone, since_year? },
 *        as JSON or a form. Never touches the birth details or the chart.
 * DELETE ?id=… removes one place that was saved by mistake.
 */

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json", "cache-control": "no-store" } });

const wire = (r: Awaited<ReturnType<typeof loadResidences>>[number]) => ({
  id: r.id,
  place_name: r.placeName,
  lat: r.lat,
  lng: r.lng,
  timezone: r.timezone,
  since_year: r.sinceYear ?? null,
  created_at: r.createdAt,
});

export async function GET(request: Request) {
  const supabase = await createRouteSupabase(request);
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return new Response("Unauthorized", { status: 401 });
  return json({ residences: (await loadResidences(supabase)).map(wire) });
}

export async function POST(request: Request) {
  const supabase = await createRouteSupabase(request);
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return new Response("Unauthorized", { status: 401 });

  let src: Record<string, unknown>;
  try {
    src = (request.headers.get("content-type") ?? "").includes("application/json")
      ? ((await request.json()) as Record<string, unknown>)
      : Object.fromEntries((await request.formData()).entries());
  } catch {
    return json({ error: "Unreadable body" }, 400);
  }
  const parsed = parseResidenceInput(src ?? {});
  if (!parsed.ok) return json({ error: parsed.error }, 400);
  const input = parsed.value;

  // The same city saved again only updates its year, so history stays a list
  // of moves rather than of saves.
  const [current] = newestFirst(await loadResidences(supabase));
  if (current?.id && current.placeName === input.placeName) {
    const { error } = await supabase.from("residences").update({ since_year: input.sinceYear }).eq("id", current.id);
    if (error) return json({ error: "Could not save where you live. Please try again." }, 500);
  } else {
    const { error } = await supabase.from("residences").insert({
      user_id: user.id,
      place_name: input.placeName,
      lat: input.lat,
      lng: input.lng,
      timezone: input.timezone,
      since_year: input.sinceYear,
    });
    if (error) return json({ error: "Could not save where you live. Please try again." }, 500);
  }
  return json({ residences: (await loadResidences(supabase)).map(wire) });
}

export async function DELETE(request: Request) {
  const supabase = await createRouteSupabase(request);
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return new Response("Unauthorized", { status: 401 });
  const id = new URL(request.url).searchParams.get("id") ?? "";
  if (!/^[0-9a-f-]{36}$/i.test(id)) return json({ error: "id must be a place id" }, 400);
  const { error } = await supabase.from("residences").delete().eq("id", id).eq("user_id", user.id);
  if (error) return json({ error: "Could not remove that place. Please try again." }, 500);
  return json({ residences: (await loadResidences(supabase)).map(wire) });
}
