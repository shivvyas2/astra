import "server-only";

/**
 * The free tools cost only arithmetic, but a script asking a thousand times a
 * minute should still wait. Per visitor and per server instance, in memory.
 */
const WINDOW_MS = 60_000;
const PER_WINDOW = 20;
const MAX_HELD = 5_000;
const seen = new Map<string, { start: number; hits: number }>();

export function toolsAllowed(visitor: string | null, now = Date.now()): boolean {
  if (!visitor) return true;
  const held = seen.get(visitor);
  const fresh = !held || now - held.start >= WINDOW_MS;
  if (fresh && seen.size >= MAX_HELD) seen.delete(seen.keys().next().value!);
  const next = fresh ? { start: now, hits: 1 } : { start: held!.start, hits: held!.hits + 1 };
  seen.set(visitor, next);
  return next.hits <= PER_WINDOW;
}

export const visitorOf = (request: Request) => request.headers.get("x-vercel-forwarded-for")?.split(",")[0].trim() || request.headers.get("x-real-ip") || null;

export function resetToolsLimitForTests(): void {
  seen.clear();
}
