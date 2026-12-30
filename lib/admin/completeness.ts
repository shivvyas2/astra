/** How much of a profile someone has filled in, for the admin's list. Pure. */

export const PROFILE_PARTS = ["picture", "first name", "last name", "birth place", "birth time"] as const;
export type ProfilePart = (typeof PROFILE_PARTS)[number];

export const USER_SORTS = ["active", "complete", "incomplete"] as const;
export type UserSort = (typeof USER_SORTS)[number];

/**
 * The parts still missing, in the order above. A birth date is not a part:
 * there is no profile without one. Someone with no profile is missing all.
 */
export function missingParts(p: { hasProfile: boolean; firstName: string; lastName: string; avatarUrl: string | null; place: string; timeKnown: boolean }): ProfilePart[] {
  if (!p.hasProfile) return [...PROFILE_PARTS];
  const has: Record<ProfilePart, boolean> = {
    picture: !!p.avatarUrl,
    "first name": !!p.firstName,
    "last name": !!p.lastName,
    "birth place": !!p.place,
    "birth time": p.timeKnown,
  };
  return PROFILE_PARTS.filter((part) => !has[part]);
}
