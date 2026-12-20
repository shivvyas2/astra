import { describe, it, expect } from "vitest";
import * as React from "react";
import { createElement } from "react";
import { renderToString } from "react-dom/server";
import { messagesFor } from "./dictionaries";

// client.tsx is written for Next's automatic JSX runtime; vitest compiles it
// with the classic one, which expects a global React.
(globalThis as { React?: typeof React }).React = React;
const { I18nProvider, useI18n } = await import("./client");

/** What a client component sees for 18 December 2026, under a provider given these props. */
function rendered(props: { region?: string | null; regionTag?: string | null }): string {
  function Show() {
    const i = useI18n();
    return createElement("span", null, `${i.intl}|${i.date("2026-12-18T12:00:00Z", { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" })}`);
  }
  return renderToString(createElement(I18nProvider, { locale: "en", messages: messagesFor("en"), ...props, children: createElement(Show) }));
}

describe("I18nProvider's region tag", () => {
  it("derives the tag from the region when it is left out", () => {
    expect(rendered({ region: "IN" })).toContain("en-IN|18 December 2026");
  });
  it("uses the server's tag when it is given", () => {
    expect(rendered({ region: "IN", regionTag: "en-GB" })).toContain("en-GB|18 December 2026");
  });
  it("treats an explicit null as no region", () => {
    expect(rendered({ region: null, regionTag: null })).toContain("en-US|December 18, 2026");
  });
});
