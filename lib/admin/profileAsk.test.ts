import { expect, it } from "vitest";
import { PROFILE_PARTS } from "./completeness";
import { profileDraft } from "./profileAsk";
import { asksForReview, REVIEW_LANGUAGES } from "./reviewAsk";
import { parseTeamMessage } from "./teamMessage";

it("names only what is missing, and explains the birth time only when it is", () => {
  const one = profileDraft("en", "Mira", ["picture"]);
  expect(one).toContain("Still to add: a profile picture.");
  expect(one).not.toContain("birth time");
  expect(profileDraft("en", "", ["birth time"])).toMatch(/^Hi,[\s\S]*rising sign/);
});
it("can be sent in every language, with a notification", () => {
  for (const { key } of REVIEW_LANGUAGES) {
    const text = profileDraft(key, "Mira", [...PROFILE_PARTS]);
    expect(text).not.toContain("undefined");
    expect(parseTeamMessage(text)).toBe(text);
    expect(asksForReview(text)).toBe(false);
  }
});
