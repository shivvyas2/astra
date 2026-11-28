/** A card an admin sends to everyone from /admin/sponsor. */
export type Campaign = {
  id: string;
  brand: string;
  headline: string;
  body: string | null;
  button: string;
  link: string;
  image: string | null;
  audience: "everyone" | "us";
  live: boolean;
  ends_at: string | null;
  created_at: string;
};

export type CampaignInput = Pick<Campaign, "brand" | "headline" | "body" | "button" | "link" | "image" | "audience" | "ends_at">;

const https = (v: string) => {
  try {
    return new URL(v).protocol === "https:";
  } catch {
    return false;
  }
};

/** The form, checked. Returns what is wrong, in words for the admin. */
export function parseCampaign(form: { get(name: string): FormDataEntryValue | null }): { ok: true; value: CampaignInput } | { ok: false; error: string } {
  const s = (k: string) => String(form.get(k) ?? "").trim();
  const brand = s("brand"), headline = s("headline"), body = s("body"), button = s("button"), link = s("link"), image = s("image"), ends = s("ends");
  if (!brand || brand.length > 40) return { ok: false, error: "Brand: 1 to 40 characters." };
  if (!headline || headline.length > 120) return { ok: false, error: "Headline: 1 to 120 characters." };
  if (body.length > 240) return { ok: false, error: "Text: up to 240 characters." };
  if (!button || button.length > 40) return { ok: false, error: "Button: 1 to 40 characters." };
  if (!https(link) || link.length > 500) return { ok: false, error: "Link must start with https://" };
  if (!https(image) || image.length > 500) return { ok: false, error: "Image: an https:// link to a picture (a product shot works best)." };
  let ends_at: string | null = null;
  if (ends) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(ends)) return { ok: false, error: "End date is not a date." };
    ends_at = `${ends}T23:59:59Z`;
    if (Date.parse(ends_at) < Date.now()) return { ok: false, error: "End date is in the past." };
  }
  return { ok: true, value: { brand, headline, body: body || null, button, link, image: image || null, audience: s("audience") === "us" ? "us" : "everyone", ends_at } };
}
