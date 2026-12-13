import { describe, expect, it } from "vitest";
import { isRegular, REGULAR } from "./regular";

const day = (n: number, hour = 9) => `2026-11-${String(n).padStart(2, "0")}T${String(hour).padStart(2, "0")}:00:00.000Z`;

describe("who is a regular", () => {
  it("is someone who asked on 10 different days", () => {
    expect(isRegular(Array.from({ length: 10 }, (_, i) => day(i + 1)))).toBe(true);
  });

  it("is not someone on 9 days, however many messages", () => {
    const many = Array.from({ length: 9 }, (_, i) => Array.from({ length: 20 }, (_, h) => day(i + 1, h))).flat();
    expect(isRegular(many)).toBe(false);
  });

  it("is not a new person", () => {
    expect(isRegular([])).toBe(false);
  });

  it("counts more messages than one query returns as regular", () => {
    expect(isRegular(Array.from({ length: REGULAR.rowCap }, () => day(1)))).toBe(true);
  });
});
