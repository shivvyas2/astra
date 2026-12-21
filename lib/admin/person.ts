/** First name, last name and picture of one person, for the admin screens. Pure; safe on server and client. */

export type Person = {
  name: string;
  firstName: string;
  lastName: string;
  /** The profile row exists (its names may still be empty). */
  hasProfile: boolean;
  avatarUrl: string | null;
};

const text = (v: unknown) => (typeof v === "string" ? v.trim() : v == null ? "" : String(v).trim());

const PUBLIC_STORAGE = "/storage/v1/object/public/";

/**
 * The picture address when it is a file in this project's own public storage
 * (the shape uploadAvatar stores: https, the project's origin, a path under
 * /storage/v1/object/public/), else null. People can write their own
 * avatar_url, so any other address would make the admin's browser contact a
 * stranger's server.
 *
 * Runs on the server (the admin payloads are filtered there, so a foreign
 * address never reaches the browser) and again in the Avatar component in the
 * browser, where Next puts NEXT_PUBLIC_SUPABASE_URL into the bundle. Where
 * that variable is not set (a test, a build without it) no address is safe.
 */
export function safeAvatarUrl(v: unknown): string | null {
  if (typeof v !== "string") return null;
  const base = process.env.NEXT_PUBLIC_SUPABASE_URL;
  if (!base) return null;
  const s = v.trim();
  try {
    const own = new URL(base);
    const url = new URL(s);
    if (own.protocol !== "https:" || url.protocol !== "https:") return null;
    if (url.origin !== own.origin || url.username || url.password) return null;
    return url.pathname.startsWith(PUBLIC_STORAGE) && url.pathname.length > PUBLIC_STORAGE.length ? s : null;
  } catch {
    return null;
  }
}

/** What a birth_profiles row says about who someone is. Stored text is shown as it is, never corrected. */
export function personOf(p: { first_name?: unknown; last_name?: unknown; avatar_url?: unknown } | null | undefined): Person {
  const firstName = text(p?.first_name);
  const lastName = text(p?.last_name);
  return { name: [firstName, lastName].filter(Boolean).join(" "), firstName, lastName, hasProfile: !!p, avatarUrl: safeAvatarUrl(p?.avatar_url) };
}

/** What one name column shows: the name, or a muted "(none)" (or "(no profile yet)" when there is no profile row). */
export function namePart(value: string, hasProfile: boolean): { text: string; muted: boolean } {
  const v = value.trim();
  if (v) return { text: v, muted: false };
  return { text: hasProfile ? "(none)" : "(no profile yet)", muted: true };
}
