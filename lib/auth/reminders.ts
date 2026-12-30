import "server-only";
import type { SupabaseClient, User } from "@supabase/supabase-js";
import { env } from "@/lib/env";
import { isMissingRelation } from "@/lib/usage/record";

/**
 * "Finish setting up": one email to people who signed up with an email and a
 * password and never typed in the code.
 *
 * The email carries no code. A code lasts an hour and the code screen needs a
 * cookie only the sign-up browser holds, so instead it links to /login: signing
 * in with the password of an unconfirmed account sends a fresh code and opens
 * the code screen (authenticate() in app/(auth)/actions.ts).
 *
 * Sent once per person, ever: public.signup_reminders remembers who has had
 * it, so the hourly job and the admin "send now" can both run any number of
 * times.
 */

/** The hourly job waits this long after sign-up before reminding. */
export const REMIND_AFTER_HOURS = 48;

const SITE = "https://astra.shivvyas.com";

/** Our own test inboxes (Resend's delivered@resend.dev and its +aliases). */
const isTestAddress = (email: string) => email.toLowerCase().endsWith("@resend.dev");

/**
 * The people due a reminder: email sign-ups never confirmed, at least
 * `minAgeHours` old, not reminded before, not banned, not a test inbox.
 * Someone who confirmed a phone number or signed in with Apple has an account
 * that works, so they are left alone.
 */
export function whoIsDue(users: User[], reminded: Set<string>, now: Date, minAgeHours: number): User[] {
  const cutoff = now.getTime() - minAgeHours * 3600_000;
  return users.filter((u) => {
    if (!u.email || u.email_confirmed_at || u.phone_confirmed_at) return false;
    if (reminded.has(u.id) || isTestAddress(u.email)) return false;
    if (u.banned_until && new Date(u.banned_until).getTime() > now.getTime()) return false;
    const providers = (u.app_metadata?.providers as string[] | undefined) ?? [u.app_metadata?.provider];
    if (!providers.includes("email")) return false;
    return new Date(u.created_at).getTime() <= cutoff;
  });
}

type Mail = { subject: string; html: string; text: string };

/** The dark card the code emails use: a heading, a paragraph, one button, a small note. */
function card(o: { subject: string; heading: string; body: string; button: string; link: string; note: string; footer: string }): Mail {
  const font = "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif";
  const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="dark"><title>${o.subject}</title></head>
<body style="margin:0;padding:0;background-color:#0a0a0b;" bgcolor="#0a0a0b">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#0a0a0b"><tr><td align="center" style="padding:24px 12px 40px;">
<table role="presentation" width="560" cellpadding="0" cellspacing="0" border="0" style="width:100%;max-width:560px;">
<tr><td style="padding:8px 20px 20px;"><img src="${SITE}/images/email/astrya.png" width="60" height="44" alt="Astrya" style="display:block;border:0;color:#dfee6b;font-family:${font};font-size:20px;font-weight:600;"></td></tr>
<tr><td bgcolor="#151518" style="background-color:#151518;border:1px solid #4b4a48;border-radius:24px;padding:28px;font-family:${font};">
<p style="margin:0 0 12px;color:#f2f0ea;font-size:22px;font-weight:600;line-height:1.3;">${o.heading}</p>
<p style="margin:0 0 20px;color:#bdbab3;font-size:16px;line-height:1.5;">${o.body}</p>
<a href="${o.link}" style="display:inline-block;background-color:#dfee6b;color:#0a0a0b;font-size:16px;font-weight:600;text-decoration:none;padding:14px 24px;border-radius:999px;">${o.button}</a>
<p style="margin:20px 0 0;color:#8a8780;font-size:14px;line-height:1.5;">${o.note}</p>
</td></tr>
<tr><td style="padding:20px;font-family:${font};color:#6f6c66;font-size:12px;line-height:1.5;">${o.footer}</td></tr>
</table></td></tr></table></body></html>`;
  const text = [o.body, "", `${o.button}: ${o.link}`, "", o.note, "", o.footer].join("\n");
  return { subject: o.subject, html, text };
}

export function reminderEmail(): Mail {
  return card({
    subject: "Your Astrya account is almost ready",
    heading: "Your chart is waiting.",
    body: "You signed up for Astrya but haven't confirmed your email yet. Sign in with the same email and password and we'll send you a 6-digit code. Once you enter it, your account is ready.",
    button: "Finish setting up",
    link: `${SITE}/login`,
    note: "Forgot the password? On the same page, choose \"Forgot password?\" or get a code by email instead.",
    footer: "If you didn't sign up, ignore this email. We won't send it again.",
  });
}

/** From the admin, to someone whose account works but who never entered birth details. */
export function birthDetailsEmail(): Mail {
  return card({
    subject: "Add your birth details to see your chart",
    heading: "Your chart needs one more step.",
    body: "Your Astrya account is ready, but it has no birth details yet. Add your birth date, place and time, and you can see your chart and ask about it. If you don't know the time, you can say so.",
    button: "Add birth details",
    link: `${SITE}/app/intake`,
    note: "You can also open Astrya on your iPhone and carry on there.",
    footer: "You are getting this because you have an Astrya account. If you don't want to use it, ignore this email.",
  });
}

/** From the admin's "Send password reset": the code is asked for in their own browser. */
export function resetInviteEmail(): Mail {
  return card({
    subject: "Reset your Astrya password",
    heading: "Choose a new password.",
    body: "Open the link, enter this email address and we'll send you a 6-digit code. Then you can choose a new password.",
    button: "Reset password",
    link: `${SITE}/forgot-password`,
    note: "The code lasts an hour. If it runs out, ask for a new one on the same page.",
    footer: "If you didn't ask for this, ignore this email. Your password stays the same.",
  });
}

/** Sends one email through Resend's API. Null when it went, else a short reason. */
export async function sendWithResend(to: string, mail: Mail): Promise<string | null> {
  const key = env.resendApiKey();
  if (!key) return "no key";
  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
    body: JSON.stringify({ from: env.reminderFrom(), to, subject: mail.subject, html: mail.html, text: mail.text }),
  });
  return res.ok ? null : `resend ${res.status}`;
}

type Send = (to: string, mail: Mail) => Promise<string | null>;

export type ReminderRun = { available: boolean; due: number; sent: number; failed: number; dryRun: boolean; to?: string[] };

async function everyUser(db: SupabaseClient): Promise<User[]> {
  const all: User[] = [];
  for (let page = 1; ; page++) {
    const { data, error } = await db.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw error;
    all.push(...data.users);
    if (data.users.length < 1000) return all;
  }
}

/**
 * Finds who is due and, unless `dryRun`, emails them and records it. Recorded
 * before sending, so a crash mid-run can at worst miss someone, never send twice.
 * Without migration 0026 or a Resend key it sends nothing.
 */
export async function runSignupReminders(
  db: SupabaseClient,
  opts: { minAgeHours: number; dryRun?: boolean; listAddresses?: boolean; send?: Send; now?: Date },
): Promise<ReminderRun> {
  const dryRun = opts.dryRun ?? false;
  const done = await db.from("signup_reminders").select("user_id");
  if (done.error) {
    if (isMissingRelation(done.error)) return { available: false, due: 0, sent: 0, failed: 0, dryRun };
    throw done.error;
  }
  const reminded = new Set((done.data ?? []).map((r: { user_id: string }) => r.user_id));
  const due = whoIsDue(await everyUser(db), reminded, opts.now ?? new Date(), opts.minAgeHours);
  const to = opts.listAddresses ? due.map((u) => u.email!) : undefined;
  const send = opts.send ?? sendWithResend;
  if (dryRun || due.length === 0 || (!opts.send && !env.resendApiKey())) {
    return { available: true, due: due.length, sent: 0, failed: 0, dryRun: dryRun || due.length > 0, to };
  }

  const mail = reminderEmail();
  let sent = 0;
  let failed = 0;
  for (const u of due) {
    const claim = await db.from("signup_reminders").insert({ user_id: u.id });
    if (claim.error) {
      // Another run got there first (primary key): theirs to send.
      failed += claim.error.code === "23505" ? 0 : 1;
      continue;
    }
    const why = await send(u.email!, mail);
    if (why) {
      // Let the next run try again.
      await db.from("signup_reminders").delete().eq("user_id", u.id);
      console.error("signup reminder not sent", why);
      failed++;
    } else sent++;
  }
  return { available: true, due: due.length, sent, failed, dryRun: false, to };
}
