"use client";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import { DrawnChart } from "@/components/DrawnChart";
import { splitReading } from "@/lib/astrology/reading";
import { useI18n } from "@/lib/i18n/client";
import { splitCharts, type ChartBlock } from "@/lib/lookups/chartBlock";

/** One of Astrya's answers. The chat and the admin's transcript both draw it, so the admin sees what the person saw. */
export function AssistantTurn({ content, streaming }: { content: string; streaming: boolean }) {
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
