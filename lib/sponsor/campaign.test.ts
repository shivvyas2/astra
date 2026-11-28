import { describe, expect, it } from "vitest";
import { parseCampaign } from "./campaign";

const form = (o: Record<string, string>) => ({ get: (k: string) => o[k] ?? null });
const good = { brand: "BeanSocks", headline: "New colour", button: "Shop", link: "https://shop.beansocks.co/", image: "https://x.test/a.webp" };

describe("the dashboard form", () => {
  it("accepts a complete card", () => {
    const r = parseCampaign(form({ ...good, audience: "us", ends: "2099-01-01" }));
    expect(r).toMatchObject({ ok: true, value: { audience: "us", ends_at: "2099-01-01T23:59:59Z", body: null } });
  });
  it("refuses links that are not https, a missing image and past end dates", () => {
    expect(parseCampaign(form({ ...good, link: "javascript:alert(1)" })).ok).toBe(false);
    expect(parseCampaign(form({ ...good, link: "http://x.test" })).ok).toBe(false);
    expect(parseCampaign(form({ ...good, image: "" })).ok).toBe(false);
    expect(parseCampaign(form({ ...good, ends: "2020-01-01" })).ok).toBe(false);
    expect(parseCampaign(form({ ...good, headline: "" })).ok).toBe(false);
  });
});
