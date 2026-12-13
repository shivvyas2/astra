import { json, requireAdminApi, safely } from "@/lib/admin/api";
import { runSignupReminders } from "@/lib/auth/reminders";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export const maxDuration = 300;

/**
 * GET /api/admin/signup-reminders — everyone who signed up by email, never
 * confirmed and has not had the "finish setting up" email, at any age, with
 * their addresses. Sends nothing.
 *
 * POST — sends it to all of them now, without the hourly job's 48-hour wait.
 * Each person still gets it once at most; 409 {error:'unavailable'} before
 * migration 0026, 503 {error:'no key'} without RESEND_API_KEY.
 */
export async function GET(request: Request) {
  const ctx = await requireAdminApi(request);
  if (ctx instanceof Response) return ctx;
  return safely("signup reminders", async () =>
    json(await runSignupReminders(ctx.db, { minAgeHours: 0, dryRun: true, listAddresses: true })),
  );
}

export async function POST(request: Request) {
  const ctx = await requireAdminApi(request);
  if (ctx instanceof Response) return ctx;
  return safely("signup reminders send", async () => {
    const run = await runSignupReminders(ctx.db, { minAgeHours: 0 });
    if (!run.available) return json({ error: "unavailable" }, 409);
    if (run.dryRun) return json({ error: "no key", ...run }, 503);
    return json(run);
  });
}
