import type { AdminConversation } from "@/lib/admin/types";
import { AdminShell } from "@/components/AdminShell";
import { fmtDate } from "@/lib/admin/format";
import { Avatar } from "@/components/admin/Avatar";
import { AssistantTurn } from "@/components/AssistantTurn";
import { MessageCard } from "@/components/admin/MessageCard";
import type { TeamMessage } from "@/lib/admin/teamMessage";

const MODE_LABEL = { vedic: "Vedic", western: "Western", numerology: "Numerology" } as const;

export function TranscriptView({ data, sent, history }: { data: AdminConversation; sent?: string; history: TeamMessage[] }) {
  const { conversation: c, messages, person } = data;

  return (
    <AdminShell title="Transcript" back={{ href: `/admin/users/${c.userId}?tab=conversations`, label: "Back to user" }}>
      <div className="mx-auto max-w-3xl">
        <div className="adm-card adm-card--white mb-5">
          <div className="flex flex-wrap items-center gap-2">
            <span className="adm-chip adm-chip--lime">{MODE_LABEL[c.mode]}</span>
            <span className="adm-label">
              Started {fmtDate(c.createdAt, { time: true })} UTC · {messages.length} messages
            </span>
          </div>
          <div className="mt-3 flex items-center gap-3">
            <Avatar name={person.name} email="" avatarUrl={person.avatarUrl} zoom />
            <span className="min-w-0 truncate text-sm">{person.name || "(no profile yet)"}</span>
          </div>
          <h2 className="mt-2 text-xl leading-snug" style={{ overflowWrap: "anywhere" }}>
            {c.title}
          </h2>
        </div>

        {/* The app's own colours and answer component: what the person sees on the web. */}
        <ol className="adm-as-seen mb-5 flex flex-col gap-6" aria-label="Chat as they see it">
          {messages.length === 0 && <li className="text-sm text-muted">No messages.</li>}
          {messages.map((m, i) => {
            const at = <span className="mt-1.5 block text-xs text-muted">{fmtDate(m.createdAt, { time: true, year: false })} UTC</span>;
            return m.role === "user" ? (
              <li key={i} className="flex flex-col items-end">
                <span className="sr-only">They asked:</span>
                <div className="max-w-[85%] whitespace-pre-wrap break-words rounded-[22px] border border-line bg-fg/[0.06] px-4 py-3 text-[15px] sm:max-w-[75%]">{m.content}</div>
                {at}
              </li>
            ) : (
              <li key={i} className="flex gap-3">
                <span aria-hidden className="w-0.5 shrink-0 rounded-full bg-accent" />
                <div className="min-w-0 flex-1">
                  <span className="sr-only">Astrya answered:</span>
                  {m.content ? <AssistantTurn content={m.content} streaming={false} /> : <p className="text-sm text-muted">Empty answer</p>}
                  {at}
                </div>
              </li>
            );
          })}
          {messages.at(-1)?.role === "user" && <li className="text-sm text-ember">This question was never answered.</li>}
        </ol>

        <MessageCard userId={c.userId} name={person.firstName || "them"} conversationId={c.id} sent={sent} history={history} />
      </div>
    </AdminShell>
  );
}
