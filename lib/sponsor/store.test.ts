import { describe, expect, it } from "vitest";
import type { Campaign } from "./campaign";
import { DAY_PRODUCT, shopUrl, SPONSOR } from "./brand";
import { decide, type SponsorEvent } from "./store";

const NOW = new Date("2026-11-28T18:00:00Z");
const at = (hoursAgo: number) => new Date(NOW.getTime() - hoursAgo * 3_600_000).toISOString();
const ev = (kind: SponsorEvent["kind"], hoursAgo: number, rating: string | null = null): SponsorEvent => ({ kind, created_at: at(hoursAgo), rating, day: at(hoursAgo).slice(0, 10) });
const card = (events: SponsorEvent[], country: string | null = "US", placement: "today" | "tool" | "profile" | "today_ios" = "today", weekday = 6) => decide({ events, country, weekday, placement, now: NOW });

describe("what someone sees", () => {
  it("is the day's product where it ships, with the code applied", () => {
    const c = card([]);
    expect(c?.kind).toBe("product");
    if (c?.kind !== "product") return;
    expect(c.product.id).toBe("espresso");
    expect(c.planet).toBe("Saturn");
    expect(c.url).toContain("/discount/NEW10");
    expect(decodeURIComponent(c.url)).toContain("/products/espresso?utm_source=astrya");
  });
  it("is the socks for everyone, saying where they ship, by where people are now", () => {
    expect(card([], "US")).toMatchObject({ kind: "product", shipsHere: true });
    expect(card([], "IN")).toMatchObject({ kind: "product", shipsHere: false });
    expect(card([], null)).toMatchObject({ kind: "product", shipsHere: false });
    expect(card([], "US", "profile")?.kind).toBe("credit");
  });
  it("names a real product for every day", () => {
    for (let d = 1; d <= 7; d++) expect(SPONSOR.products.some((p) => p.id === DAY_PRODUCT[d].product)).toBe(true);
  });
  it("goes for a week when hidden, and a month when called annoying", () => {
    expect(card([ev("hide", 24 * 6)])).toBeNull();
    expect(card([ev("hide", 24 * 8)])?.kind).toBe("product");
    expect(card([ev("feedback", 24 * 29, "annoying")])).toBeNull();
    expect(card([ev("feedback", 24 * 31, "annoying")])?.kind).toBe("product");
    expect(card([ev("feedback", 1, "useful")])?.kind).toBe("product");
  });
  it("asks once, after a tap and a little while", () => {
    expect(card([ev("click", 0.2)])?.kind).toBe("product");
    expect(card([ev("click", 1)])).toEqual({ kind: "ask", brand: "BeanSocks", clicked: true });
    expect(card([ev("click", 1), ev("feedback", 0.5, "fine")])?.kind).toBe("product");
  });
  it("asks once after a week of seeing it, never on a public page", () => {
    const week = Array.from({ length: 7 }, (_, i) => ev("view", 24 * i + 1));
    expect(card(week)).toMatchObject({ kind: "ask", clicked: false });
    expect(card(week.slice(1))?.kind).toBe("product");
    expect(card([ev("click", 5)], "US", "tool")?.kind).toBe("product");
    expect(card(week, "IN")?.kind).toBe("ask");
  });
});

it("sends the whole shop when there is no product", () => {
  expect(decodeURIComponent(shopUrl(null, "tool"))).toContain("redirect=/?utm_source=astrya");
});

describe("a card sent from the dashboard", () => {
  const campaign: Campaign = { id: "11111111-1111-1111-1111-111111111111", brand: "BeanSocks", headline: "The Milk is back", body: null, button: "Shop", link: "https://shop.beansocks.co/", image: "https://x.test/a.webp", audience: "everyone", live: true, ends_at: null, created_at: "2026-11-28T00:00:00Z" };
  const with_ = (events: SponsorEvent[], country: string | null, c = campaign, placement: "today" | "profile" = "today") => decide({ events, country, weekday: 6, placement, now: NOW, campaign: c });
  it("replaces the daily card for everyone", () => {
    expect(with_([], "IN")).toMatchObject({ kind: "campaign", headline: "The Milk is back", url: "https://shop.beansocks.co/" });
    expect(with_([], "US")?.kind).toBe("campaign");
  });
  it("reaches only the US when sent to the US", () => {
    const us = { ...campaign, audience: "us" as const };
    expect(with_([], "US", us)?.kind).toBe("campaign");
    expect(with_([], "IN", us)?.kind).toBe("product");
  });
  it("still respects hide, annoying and Profile", () => {
    expect(with_([ev("hide", 1)], "US")).toBeNull();
    expect(with_([ev("feedback", 1, "annoying")], "US")).toBeNull();
    expect(with_([], "US", campaign, "profile")?.kind).toBe("credit");
  });
});
