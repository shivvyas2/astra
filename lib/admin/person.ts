/** First name, last name and picture of one person, for the admin screens. Pure; safe on server and client. */

export type Person = { name: string; firstName: string; lastName: string; avatarUrl: string | null };

const text = (v: unknown) => (typeof v === "string" ? v.trim() : v == null ? "" : String(v).trim());

/** The picture address when it is an https one, else null. Anything else is treated as no picture. */
export function safeAvatarUrl(v: unknown): string | null {
  if (typeof v !== "string") return null;
  const s = v.trim();
  return s.startsWith("https://") && s.length > "https://".length ? s : null;
}

/** What a birth_profiles row says about who someone is. Stored text is shown as it is, never corrected. */
export function personOf(p: { first_name?: unknown; last_name?: unknown; avatar_url?: unknown } | null | undefined): Person {
  const firstName = text(p?.first_name);
  const lastName = text(p?.last_name);
  return { name: [firstName, lastName].filter(Boolean).join(" "), firstName, lastName, avatarUrl: safeAvatarUrl(p?.avatar_url) };
}

/** What one name column shows: the name, or a muted "(none)" (or "(no profile yet)" when there is no profile row). */
export function namePart(value: string, hasProfile: boolean): { text: string; muted: boolean } {
  const v = value.trim();
  if (v) return { text: v, muted: false };
  return { text: hasProfile ? "(none)" : "(no profile yet)", muted: true };
}
