import { describe, it, expect, vi, beforeEach } from "vitest";

const { stored, saveBirthProfile } = vi.hoisted(() => ({
  stored: vi.fn(async (): Promise<{ data: unknown }> => ({ data: null })),
  saveBirthProfile: vi.fn(async () => {}),
}));

vi.mock("next/navigation", () => ({
  redirect: (to: string) => {
    throw new Error(`redirect:${to}`);
  },
}));
vi.mock("@/lib/supabase/server", () => ({
  createServerSupabase: async () => ({
    auth: { getUser: async () => ({ data: { user: { id: "user-1" } } }) },
    from: () => ({
      select: () => ({ maybeSingle: stored }),
      update: () => ({ eq: async () => ({ error: null }) }),
    }),
  }),
}));
vi.mock("@/lib/supabase/admin", () => ({ createAdminSupabase: vi.fn() }));
vi.mock("@/lib/data/birthProfile", () => ({ saveBirthProfile }));
vi.mock("@/lib/i18n/server", () => ({ getLocale: async () => "en" }));

import { saveIntake } from "./actions";

const mine = {
  first_name: "Kavya",
  last_name: "Rao",
  birth_date: "1994-03-12",
  birth_time: "08:15",
  place_name: "Pune, India",
  lat: "18.52",
  lng: "73.86",
  timezone: "Asia/Kolkata",
};

function form(fields: Record<string, string>) {
  const fd = new FormData();
  for (const [k, v] of Object.entries(fields)) fd.set(k, v);
  return fd;
}

beforeEach(() => {
  saveBirthProfile.mockClear();
  stored.mockReset();
  stored.mockResolvedValue({ data: null });
});

describe("saveIntake: the account's own name", () => {
  it("refuses a new name that is not a name", async () => {
    await expect(saveIntake(form({ ...mine, first_name: "asdf" }))).rejects.toThrow(
      "That doesn't look like a name. Please enter your real first name.",
    );
    expect(saveBirthProfile).not.toHaveBeenCalled();
  });

  it("saves a real name", async () => {
    await expect(saveIntake(form(mine))).rejects.toThrow("redirect:/app");
    expect(saveBirthProfile).toHaveBeenCalledWith(expect.objectContaining({ firstName: "Kavya", lastName: "Rao" }));
  });

  it("saves other changes when an older stored name comes back unchanged", async () => {
    stored.mockResolvedValue({ data: { user_id: "user-1", first_name: "Kavya123", last_name: "Rao" } });
    await expect(saveIntake(form({ ...mine, first_name: "Kavya123" }))).rejects.toThrow("redirect:/app");
    expect(saveBirthProfile).toHaveBeenCalledWith(expect.objectContaining({ firstName: "Kavya123" }));
  });

  it("refuses a stored name changed to another that is not a name", async () => {
    stored.mockResolvedValue({ data: { user_id: "user-1", first_name: "Kavya123", last_name: "Rao" } });
    await expect(saveIntake(form({ ...mine, first_name: "Kavya1234" }))).rejects.toThrow("Use letters only for your name.");
    expect(saveBirthProfile).not.toHaveBeenCalled();
  });
});
