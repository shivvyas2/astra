"use client";

import { useState } from "react";
import { useFormStatus } from "react-dom";
import { messageUser } from "@/app/admin/actions";
import { fmtAgo } from "@/lib/admin/format";
import { CONTACT_EMAIL } from "@/lib/billing/copy";
import { asksForReview, REVIEW_LANGUAGES, reviewDraft, type ReviewLanguage } from "@/lib/admin/reviewAsk";
import type { ProfilePart } from "@/lib/admin/completeness";
import { profileDraft } from "@/lib/admin/profileAsk";
import { plainNote, TEAM_MAX, TEAM_TITLE, teamPreview, type TeamMessage } from "@/lib/admin/teamMessage";

function Send({ name, empty }: { name: string; empty: boolean }) {
  const { pending } = useFormStatus();
  return (
    <button className="adm-pill adm-pill--dark" type="submit" disabled={pending || empty}>
      {pending ? "Sending…" : `Send to ${name}`}
    </button>
  );
}

/** One ready-made note, in each language. It fills the box; nothing is sent. */
function Drafts({ label, write, note }: { label: string; write: (l: ReviewLanguage) => void; note?: string }) {
  return (
    <div className="flex flex-wrap items-center gap-2" role="group" aria-label={label}>
      <span className="adm-label mr-1">{label}</span>
      {REVIEW_LANGUAGES.map((l) => (
        <button key={l.key} type="button" className="adm-pill adm-pill--sm" onClick={() => write(l.key)}>
          {l.label}
        </button>
      ))}
      {note && <span className="adm-label">{note}</span>}
    </div>
  );
}

/** `reached` is the ?sent= value the action redirects with: a device count, "quiet", "failed" or "invalid". */
export function sentNote(sent: string | undefined): string | null {
  if (!sent) return null;
  if (sent === "invalid") return `Not sent: write something, up to ${TEAM_MAX} characters.`;
  if (sent === "failed") return "Not sent. Try again in a minute.";
  if (sent === "quiet") return "Sent. The review request is in their Alerts, without a notification.";
  const n = Number(sent);
  if (!Number.isInteger(n) || n < 0) return null;
  return n === 0 ? "Saved to their Alerts. No notification was delivered, so they will see it when they next open Astrya." : `Sent. It is in their Alerts, and ${n} ${n === 1 ? "device was" : "devices were"} notified.`;
}

export function MessageCard({ userId, firstName, conversationId, sent, history, missing = [] }: { userId: string; firstName: string; conversationId?: string; sent?: string; history: TeamMessage[]; missing?: ProfilePart[] }) {
  const [text, setText] = useState("");
  const note = sentNote(sent);
  const name = firstName || "them";
  const review = asksForReview(text);
  const asked = history.find((m) => asksForReview(m.detail));
  return (
    <section className="adm-card mb-5" id="message" aria-labelledby="message-title">
      <h2 id="message-title" className="font-medium">Message {name}</h2>
      <p className="adm-label mt-1">
        It goes to their Alerts, with a notification if they allow them, titled “{TEAM_TITLE}”. They cannot reply there, so include an email address if you want an answer.
      </p>
      {note && <p className="adm-note mt-3" role="status">{note}</p>}
      <form action={messageUser} className="mt-3 flex flex-col gap-3">
        <input type="hidden" name="user_id" value={userId} />
        {conversationId && <input type="hidden" name="conversation_id" value={conversationId} />}
        <label htmlFor="team-message" className="sr-only">Message</label>
        <textarea id="team-message" name="message" required maxLength={TEAM_MAX} rows={text.includes("\n\n") ? 9 : 4} value={text} onChange={(e) => setText(e.target.value)} className="adm-textarea" placeholder="Write your message" />
        {/* Only while the box is empty, so a draft never replaces what was typed. */}
        {!text.trim() && (
          <div className="flex flex-col gap-2">
            {missing.length > 0 && <Drafts label="Ask to complete their profile in" write={(l) => setText(profileDraft(l, firstName, missing))} />}
            <Drafts label="Ask for an App Store review in" write={(l) => setText(reviewDraft(l, firstName, CONTACT_EMAIL))} note={asked && `Already asked ${fmtAgo(asked.created_at)}`} />
          </div>
        )}
        {review && <p className="adm-label">A review request goes to their Alerts without a notification: Apple does not allow notifications for promotion. Do not offer anything in return.</p>}
        {text.trim() && (
          <div className="adm-as-seen" style={{ padding: 16 }}>
            <p className="text-sm text-muted">{review ? "In their Alerts" : "On their lock screen"}</p>
            <p className="mt-1 text-[15px] font-semibold text-fg">{TEAM_TITLE}</p>
            <p className="text-[15px] text-fg" style={{ overflowWrap: "anywhere" }}>{teamPreview(text)}</p>
          </div>
        )}
        <div className="flex flex-wrap items-center gap-3">
          <Send name={name} empty={!text.trim()} />
          <span className="adm-label tabular-nums">{text.length} of {TEAM_MAX}</span>
        </div>
      </form>
      {history.length > 0 && (
        <details className="mt-4">
          <summary className="cursor-pointer text-sm">Sent before ({history.length})</summary>
          <ul className="mt-2 flex flex-col">
            {history.map((m) => (
              <li key={m.id} className="py-3 text-sm" style={{ borderTop: "1px solid var(--adm-hair)" }}>
                <span className="block whitespace-pre-line" style={{ overflowWrap: "anywhere" }}>{plainNote(m.detail)}</span>
                <span className="adm-label mt-1 block">Sent {fmtAgo(m.created_at)} · {m.read_at ? `opened ${fmtAgo(m.read_at)}` : "not opened in the iPhone app"}</span>
              </li>
            ))}
          </ul>
        </details>
      )}
    </section>
  );
}
