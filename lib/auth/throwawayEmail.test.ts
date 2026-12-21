import { describe, it, expect } from "vitest";
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
import { codeError, DISPOSABLE_DOMAINS, isDisposableEmail, THROWAWAY_EMAIL_MESSAGE } from "./pendingCode";
import { authErrorMessage } from "@/lib/i18n/errors";
import { en } from "@/lib/i18n/en";
import { hi } from "@/lib/i18n/hi";
import { gu } from "@/lib/i18n/gu";
import type { I18n } from "@/lib/i18n/core";

/** The migration that seeds the sign-up hook's table, read as text. */
const dir = join(process.cwd(), "supabase", "migrations");
const file = readdirSync(dir).find((f) => /^\d{4}_blocked_email_domains\.sql$/.test(f));
const sql = file ? readFileSync(join(dir, file), "utf8") : "";

/** Every quoted domain in the seed's `insert into public.blocked_email_domains ... values (...)`. */
function seeded(text: string): string[] {
  const insert = text.match(/insert into public\.blocked_email_domains\s*\(domain\)\s*values([\s\S]*?);/i);
  return insert ? [...insert[1].matchAll(/\(\s*'([^']+)'\s*\)/g)].map((m) => m[1]) : [];
}

describe("the sign-up hook's blocked domains", () => {
  it("has its migration", () => {
    expect(file).toBeTruthy();
  });

  it("seeds every domain the website refuses, and no others", () => {
    const seed = seeded(sql);
    expect(DISPOSABLE_DOMAINS.filter((d) => !seed.includes(d))).toEqual([]);
    expect(seed.filter((d) => !DISPOSABLE_DOMAINS.includes(d))).toEqual([]);
  });

  it("keeps the list lower case and without repeats", () => {
    for (const d of DISPOSABLE_DOMAINS) expect(d).toBe(d.toLowerCase());
    expect(new Set(DISPOSABLE_DOMAINS).size).toBe(DISPOSABLE_DOMAINS.length);
  });

  it("answers with the same message the website recognises", () => {
    expect(THROWAWAY_EMAIL_MESSAGE).toBe("Please sign up with a permanent email address.");
    expect(sql).toContain(`'${THROWAWAY_EMAIL_MESSAGE}'`);
  });

  it("refuses a subdomain, and leaves Apple's relay and look-alikes alone", () => {
    expect(isDisposableEmail("someone@inbox.mailinator.com")).toBe(true);
    expect(isDisposableEmail("someone@privaterelay.appleid.com")).toBe(false);
    expect(isDisposableEmail("someone@notmailinator.com")).toBe(false);
  });
});

describe("the hook's refusal on the website", () => {
  const i18n = (locale: "en" | "hi" | "gu", t: unknown) => ({ locale, t }) as unknown as I18n;

  it("becomes the website's own code, however Supabase words around it", () => {
    expect(codeError(THROWAWAY_EMAIL_MESSAGE)).toBe("emailDisposable");
    expect(codeError(`Hook error: ${THROWAWAY_EMAIL_MESSAGE}`, "sendFailed")).toBe("emailDisposable");
  });

  it("reads in each language", () => {
    expect(authErrorMessage(i18n("en", en), codeError(THROWAWAY_EMAIL_MESSAGE))).toBe(en.auth.errors.emailDisposable);
    expect(authErrorMessage(i18n("hi", hi), codeError(THROWAWAY_EMAIL_MESSAGE))).toBe(hi.auth.errors.emailDisposable);
    expect(authErrorMessage(i18n("gu", gu), codeError(THROWAWAY_EMAIL_MESSAGE))).toBe(gu.auth.errors.emailDisposable);
    // The raw message, should it ever reach the page unmapped.
    expect(authErrorMessage(i18n("hi", hi), THROWAWAY_EMAIL_MESSAGE)).toBe(hi.auth.errors.emailDisposable);
  });
});
