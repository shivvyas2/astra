"use client";
import { SponsorCard } from "@/components/SponsorCard";
import { useEffect, useLayoutEffect, useRef, useState, type CSSProperties } from "react";
import { useRouter } from "next/navigation";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import type { ChatMode } from "@/lib/astrology/types";
import { ScreenHeader } from "@/components/ScreenHeader";
import { splitReading } from "@/lib/astrology/reading";
import { useI18n } from "@/lib/i18n/client";
import dynamic from "next/dynamic";
import { splitCharts, type ChartBlock } from "@/lib/lookups/chartBlock";
import { DrawnChart } from "@/components/DrawnChart";
import { splitCard, type MatchCard as Card } from "@/lib/compat/matchCard";

type Msg = { role: "user" | "assistant"; content: string; card?: Card | null; failed?: boolean };

const MODES: { key: ChatMode; chip: string }[] = [
  { key: "vedic", chip: "var(--ember)" },
  { key: "western", chip: "var(--violet)" },
  { key: "numerology", chip: "var(--accent)" },
];

// Loaded when a match is first raised: it brings the birth form with it.
const MatchCard = dynamic(() => import("@/components/MatchCard").then((m) => m.MatchCard));

// How close to the bottom (px) still counts as "following the stream".
const NEAR_BOTTOM_PX = 80;

export function Chat({
  firstName,
  initialConversationId,
  initialMessages = [],
  initialTradition = "vedic",
  autostart = false,
  matchWith,
  initialQuestion,
}: {
  firstName?: string;
  initialConversationId?: string;
  initialMessages?: Msg[];
  initialTradition?: ChatMode;
  autostart?: boolean;
  /** A new match reading about the user and this saved person. */
  matchWith?: { id: string; name: string };
  /** Asked as soon as the reading opens, as if typed. */
  initialQuestion?: string;
}) {
  const router = useRouter();
  const { t, f } = useI18n();
  const [tradition, setTradition] = useState<ChatMode>(initialTradition);
  const [deep, setDeep] = useState(false);
  const [messages, setMessages] = useState<Msg[]>(initialMessages);
  const [input, setInput] = useState("");
  const [busy, setBusy] = useState(false);
  const [atBottom, setAtBottom] = useState(true);
  const convId = useRef<string | undefined>(initialConversationId);
  const scrollRef = useRef<HTMLDivElement>(null);
  const atBottomRef = useRef(true);
  const countRef = useRef(messages.length);
  const started = useRef(false);

  // What to send again if the newest reply fails.
  const lastAsk = useRef<{ text: string; personId?: string } | null>(null);

  async function send(textArg?: string, silent = false, personId?: string) {
    const text = (textArg ?? input).trim();
    if (!text || busy) return;
    if (textArg === undefined) setInput("");
    lastAsk.current = { text, personId };
    setBusy(true);
    const wasNew = !convId.current;

    setMessages((m) =>
      silent
        ? [...m, { role: "assistant", content: "" }]
        : [...m, { role: "user", content: text }, { role: "assistant", content: "" }],
    );
    const setLast = (content: string, failed = false) =>
      setMessages((m) => {
        const copy = [...m];
        copy[copy.length - 1] = { role: "assistant", content, failed };
        return copy;
      });

    try {
      const res = await fetch("/api/chat", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          conversationId: convId.current,
          tradition,
          message: text,
          deep,
          // The first turn of a match, or the one a confirm card sends; the
          // conversation keeps the person after that.
          personId: personId ?? (convId.current ? undefined : matchWith?.id),
          cards: true,
        }),
      });
      convId.current = res.headers.get("x-conversation-id") ?? convId.current;
      // 429: a daily limit (lib/usage/limits.ts); its body is the message to show.
      if (res.status === 429) return setLast((await res.text()) || t.chat.limitReached);
      if (!res.ok || !res.body) return setLast(t.chat.unanswered, true);

      const reader = res.body.getReader();
      const decoder = new TextDecoder();
      let raw = "";
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        raw += decoder.decode(value, { stream: true });
        const { text: shown, card, failed } = splitCard(raw);
        setMessages((m) => {
          const copy = [...m];
          copy[copy.length - 1] = { role: "assistant", content: failed && !shown.trim() ? t.chat.unanswered : shown, card, failed };
          return copy;
        });
      }
    } catch {
      setLast(t.chat.unanswered, true);
    } finally {
      setBusy(false);
      if (wasNew && convId.current) router.refresh(); // update sidebar with the new reading
    }
  }

  /** Asks the newest question again, in place of the reply that failed. */
  function tryAgain() {
    const last = messages.at(-1);
    const question = lastAsk.current?.text ?? messages.filter((m) => m.role === "user").at(-1)?.content;
    if (!question || busy) return;
    if (last?.role === "assistant") setMessages((m) => m.slice(0, -1));
    void send(question, true, lastAsk.current?.personId);
  }

  // Auto intro reading on first login (no prior readings).
  useEffect(() => {
    if (started.current || messages.length > 0) return;
    if (initialQuestion) {
      started.current = true;
      void send(initialQuestion);
    } else if (autostart) {
      started.current = true;
      void send(t.chat.welcome, true);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // The reader's position lives in a ref; state only changes when it flips, so
  // ordinary scrolling never re-renders the transcript.
  function onScroll() {
    const el = scrollRef.current;
    if (!el) return;
    const near = el.scrollHeight - el.scrollTop - el.clientHeight < NEAR_BOTTOM_PX;
    if (near !== atBottomRef.current) {
      atBottomRef.current = near;
      setAtBottom(near);
    }
  }

  function jumpToLatest() {
    const el = scrollRef.current;
    if (!el) return;
    el.scrollTop = el.scrollHeight;
    atBottomRef.current = true;
    setAtBottom(true);
  }

  // Follow the stream only while the reader is already at the bottom. A new
  // turn (the message count grew) always brings the latest message into view.
  useLayoutEffect(() => {
    const el = scrollRef.current;
    const grew = messages.length > countRef.current;
    countRef.current = messages.length;
    if (!el || !(grew || atBottomRef.current)) return;
    el.scrollTop = el.scrollHeight;
    if (!atBottomRef.current) {
      atBottomRef.current = true;
      setAtBottom(true);
    }
  }, [messages]);

  const empty = messages.length === 0;
  const mode = MODES.find((m) => m.key === tradition) ?? MODES[0];

  const modeBar = (
    <div>
      <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t.chat.tradition}>
        {MODES.map((m) => {
          const on = tradition === m.key;
          return (
            <button
              key={m.key}
              type="button"
              onClick={() => setTradition(m.key)}
              aria-pressed={on}
              className={`brut-chip${on ? " is-active" : ""}`}
              style={{ "--chip": m.chip } as CSSProperties}
            >
              {t.traditions[m.key].label}
            </button>
          );
        })}
        <button
          type="button"
          onClick={() => setDeep((d) => !d)}
          aria-pressed={deep}
          title={t.chat.deepTitle}
          className={`brut-chip ml-auto${deep ? " is-active" : ""}`}
          style={{ "--chip": "var(--fg)" } as CSSProperties}
        >
          {t.chat.deep}
        </button>
      </div>
      <p className="mt-2 text-xs text-muted">{t.traditions[mode.key].blurb}</p>
    </div>
  );

  const composer = (
    <div className="relative mx-auto w-full max-w-2xl">
      {!empty && !atBottom && (
        <div className="pointer-events-none absolute inset-x-0 bottom-full z-10 mb-3 flex justify-center">
          <button type="button" onClick={jumpToLatest} className="brut-btn brut-btn-secondary pointer-events-auto px-3 py-2 text-xs">
            {t.chat.jump}
          </button>
        </div>
      )}
      <div className="flex items-center gap-2 rounded-[26px] border border-line bg-fg/[0.04] py-1.5 pl-[18px] pr-1.5 transition-colors focus-within:border-fg">
        <input
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={(e) => e.key === "Enter" && send()}
          placeholder={matchWith ? f(t.chat.askAbout, { name: matchWith.name }) : t.chat.ask}
          className="min-w-0 flex-1 bg-transparent py-1.5 text-[15px] text-fg outline-none placeholder:text-muted"
        />
        <button onClick={() => send()} disabled={busy || !input.trim()} aria-label={t.chat.send}
          className="circle-btn circle-btn-accent h-10 w-10">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="none"><path d="M12 19V5M5 12l7-7 7 7" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round" /></svg>
        </button>
      </div>
      {!empty && <div className="mt-3">{modeBar}</div>}
      <p className="mt-3 text-center text-[11px] text-muted">{t.common.disclaimer}</p>
    </div>
  );

  return (
    <div className="flex h-full flex-col">
      {empty ? (
        <div className="flex-1 overflow-y-auto">
          <div className="mx-auto flex min-h-full w-full max-w-2xl flex-col items-center justify-center gap-8 px-4 py-8">
            <div className="w-full animate-fade-up">
              <ScreenHeader
                eyebrow={t.chat.eyebrow}
                title={firstName ? f(t.chat.titleNamed, { name: firstName }) : t.chat.title}
                arrow
                size="xl"
                blurb={t.chat.blurb}
              />
            </div>
            <div className="w-full animate-fade-up delay-1">
              <div className="mb-3">{modeBar}</div>
              {composer}
            </div>
            {/* Below the question box, never inside an answer. */}
            <SponsorCard placement="ask" className="w-full" />
          </div>
        </div>
      ) : (
        <>
          <div ref={scrollRef} onScroll={onScroll} className="flex-1 overflow-y-auto overscroll-contain px-4 pt-6 pb-10">
            <div className="mx-auto max-w-2xl space-y-6">
              {messages.map((m, i) => {
                const streaming = busy && i === messages.length - 1;
                return m.role === "user" ? (
                  <div key={i} className="flex justify-end animate-fade-up">
                    <div className="max-w-[85%] whitespace-pre-wrap break-words rounded-[22px] border border-line bg-fg/[0.06] px-4 py-3 text-[15px] sm:max-w-[75%]">
                      {m.content}
                    </div>
                  </div>
                ) : (
                  <div key={i} className="flex gap-3 animate-fade-up">
                    <span aria-hidden className="w-0.5 shrink-0 rounded-full bg-accent" />
                    <div className="min-w-0 flex-1">
                    <AssistantTurn content={m.content} streaming={streaming} />
                    {m.failed && !busy && i === messages.length - 1 && <TryAgain onClick={tryAgain} />}
                    {/* Only the newest reply's card can still be answered. */}
                    {m.card && !busy && i === messages.length - 1 && (
                      <MatchCard
                        card={m.card}
                        busy={busy}
                        onMatched={(personId, question) => void send(question, false, personId)}
                        onDismiss={() => setMessages((all) => all.map((x, j) => (j === i ? { ...x, card: null } : x)))}
                      />
                    )}
                    </div>
                  </div>
                );
              })}
              {/* Reopened with the last question never answered. */}
              {!busy && messages.at(-1)?.role === "user" && (
                <div className="flex gap-3">
                  <span aria-hidden className="w-0.5 shrink-0 rounded-full bg-accent" />
                  <div>
                    <p className="text-[15px] text-muted">{t.chat.unanswered}</p>
                    <TryAgain onClick={tryAgain} />
                  </div>
                </div>
              )}
            </div>
          </div>
          <div className="px-4 pt-2" style={{ paddingBottom: "max(1rem, env(safe-area-inset-bottom))" }}>{composer}</div>
        </>
      )}
    </div>
  );
}

function TryAgain({ onClick }: { onClick: () => void }) {
  const { t } = useI18n();
  return (
    <button type="button" onClick={onClick} className="brut-btn brut-btn-secondary mt-3 min-h-[44px] px-4 text-sm">
      {t.chat.tryAgain}
    </button>
  );
}

function AssistantTurn({ content, streaming }: { content: string; streaming: boolean }) {
  const { t } = useI18n();
  if (!content) return <span className="animate-shimmer text-sm text-muted">{t.chat.reading}</span>;
  // The body, then the lime "In simple words" callout, then the chart facts
  // the reading rests on, folded into "Why Astrya said this".
  // Charts it drew come first, whole, above the words.
  const parts = splitCharts(content);
  const charts = parts.filter((p): p is ChartBlock => typeof p !== "string");
  const { main, simple, basis } = splitReading(parts.filter((p) => typeof p === "string").join("\n"));
  const caret = <span className="caret">▍</span>;
  return (
    <>
    {charts.map((c, i) => <DrawnChart key={i} block={c} />)}
    {charts.length > 0 && streaming && !main.trim() && <span className="animate-shimmer text-sm text-muted">{t.chat.reading}</span>}
    <div className="prose-reading max-w-none break-words text-[15px] text-fg">
      {main.trim() && <ReactMarkdown remarkPlugins={[remarkGfm]}>{main}</ReactMarkdown>}
      {streaming && simple === null && basis === null && caret}
      {simple !== null && (
        <div className="callout-simple">
          <ReactMarkdown remarkPlugins={[remarkGfm]}>{simple}</ReactMarkdown>
          {streaming && basis === null && caret}
        </div>
      )}
      {basis !== null && <ChartBasis facts={basis} streaming={streaming} />}
    </div>
    </>
  );
}

/** The computed facts a reading rests on, behind a toggle, so it can be checked against the chart. */
function ChartBasis({ facts, streaming }: { facts: string[]; streaming: boolean }) {
  const { t } = useI18n();
  if (facts.length === 0 && !streaming) return null;
  return (
    <details className="group mt-3 rounded-[14px] border border-line bg-fg/[0.03]">
      <summary className="flex cursor-pointer list-none items-center justify-between gap-3 px-4 py-3 text-sm font-medium [&::-webkit-details-marker]:hidden">
        <span className="flex items-center gap-2">
          {t.chat.why}
        </span>
        <span aria-hidden className="text-muted transition-transform group-open:rotate-45">+</span>
      </summary>
      <div className="px-4 pb-3">
        <p className="basis-note text-xs text-muted">{t.chat.basisNote}</p>
        <ul className="basis-list">
          {facts.map((f, i) => (
            <li key={i} className="m-0 border-t border-rule py-2 text-sm text-fg">{f}</li>
          ))}
        </ul>
        {streaming && <span className="caret">▍</span>}
      </div>
    </details>
  );
}
