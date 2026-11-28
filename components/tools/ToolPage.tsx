import Link from "next/link";
import { getI18n } from "@/lib/i18n/server";
import { TOOLS, TOOL_LOCALES, toolPath, type Tool, type ToolLocale } from "@/lib/tools/paths";
import { LOCALE_LABEL } from "@/lib/i18n/config";
import { SponsorCard } from "@/components/SponsorCard";

/** The frame every free tool shares: where you are, the others, the language, and the way in. */
export async function ToolPage({ tool, locale, children }: { tool: Tool; locale: ToolLocale; children: React.ReactNode }) {
  const { t } = await getI18n();
  const x = t.tools;
  const page = tool === "kundli" ? x.kundli : tool === "kundli-matching" ? x.matching : x.panchang;
  return (
    <div className="min-h-screen">
      <header className="mx-auto flex max-w-3xl flex-wrap items-center justify-between gap-3 px-5 pt-6">
        <Link href="/" className="text-lg font-semibold tracking-tight">Astrya</Link>
        <nav aria-label={x.free} className="flex flex-wrap gap-2">
          {TOOLS.map((other) => (
            <Link key={other} href={toolPath(other, locale)} aria-current={other === tool ? "page" : undefined} className={`brut-chip${other === tool ? " is-active" : ""}`}>
              {x.nav[other]}
            </Link>
          ))}
        </nav>
      </header>
      <main className="mx-auto max-w-3xl px-5 pb-16 pt-8">
        <p className="screen-eyebrow">{x.free}</p>
        <h1 className="headline mt-3 text-4xl sm:text-5xl">{"title" in page ? page.title : ""}</h1>
        {children}
        <section className="brut-card mt-10 p-6">
          <h2 className="headline text-2xl">{x.cta.title}</h2>
          <p className="mt-2 text-sm text-muted">{x.cta.body}</p>
          <div className="mt-4 flex flex-wrap items-center gap-4">
            <Link href="/signup" className="brut-btn brut-btn-primary brut-btn-arrow px-5 py-3">{x.cta.button}</Link>
            <a href="https://apps.apple.com/app/id6805243295" className="text-sm underline underline-offset-2">{x.cta.app}</a>
          </div>
        </section>
        <SponsorCard placement="tool" signedIn={false} className="mt-6" />
        <nav aria-label={x.language} className="mt-8 flex flex-wrap items-center gap-3 text-sm text-muted">
          <span>{x.language}:</span>
          {TOOL_LOCALES.map((l) => (
            <Link key={l} href={toolPath(tool, l)} hrefLang={l} lang={l} aria-current={l === locale ? "page" : undefined} className={l === locale ? "text-fg" : "underline underline-offset-2"}>
              {LOCALE_LABEL[l]}
            </Link>
          ))}
        </nav>
      </main>
    </div>
  );
}
