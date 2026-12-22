import type { Metadata } from "next";
import Link from "next/link";
import { WEB_START, releasedVersions, type Release } from "@/lib/releases";

const APP_STORE_URL = "https://apps.apple.com/app/id6805243295";

export const metadata: Metadata = {
  title: "What's new · Astrya",
  description: "How Astrya for iPhone and iPad took shape, version by version.",
};

const month = new Intl.DateTimeFormat("en-US", { month: "long", year: "numeric", timeZone: "UTC" });

type MilestoneProps = { id: string; label: string; release: Omit<Release, "version"> & { released: string }; latest?: boolean };

/** One point on the timeline. The newest one is filled in. */
function Milestone({ id, label, release, latest = false }: MilestoneProps) {
  return (
    <li id={id} className="relative scroll-mt-8 pb-12 pl-6 last:pb-0 sm:pl-9">
      <span
        aria-hidden
        className={`absolute -left-[7px] top-1 size-[13px] rounded-full border-2 border-accent ${latest ? "bg-accent" : "bg-bg"}`}
      />
      <p className="flex flex-wrap gap-x-3 text-sm text-muted">
        <span className="font-semibold text-fg">{label}</span>
        <time dateTime={release.released}>{month.format(new Date(`${release.released}-01`))}</time>
      </p>
      <h2 className="mt-2 text-2xl font-semibold">{release.headline}</h2>
      <dl className="mt-4 space-y-4">
        {release.notes.map((note) => (
          <div key={note.title}>
            <dt className="font-semibold">{note.title}</dt>
            <dd className="mt-1 text-[15px] leading-relaxed text-muted">{note.body}</dd>
          </div>
        ))}
      </dl>
    </li>
  );
}

/**
 * What changed in each App Store version, newest first, on a timeline that
 * starts with the website. English only, so it is marked as English for
 * readers whose site is in another language. The words come from
 * lib/releases.ts; a version shows up here once it has a release month.
 */
export default function ChangelogPage() {
  return (
    <main lang="en" className="min-h-dvh bg-bg text-fg">
      <div className="mx-auto max-w-2xl px-4 py-12 sm:px-6 sm:py-16">
        <Link href="/" className="eyebrow">Astrya</Link>
        <h1 className="headline mt-4 text-5xl sm:text-6xl">What&apos;s new</h1>
        <p className="mt-4 text-[15px] leading-relaxed text-muted">
          How Astrya took shape: every version that changed the app, newest first.
        </p>
        <a href={APP_STORE_URL} className="brut-btn brut-btn-accent brut-btn-arrow mt-6 inline-flex min-h-[48px] px-5">
          Get Astrya on the App Store
        </a>

        <ol className="mt-12 border-l border-line">
          {releasedVersions().map((release, i) => (
            <Milestone key={release.version} id={`v${release.version}`} label={`Version ${release.version}`} release={release} latest={i === 0} />
          ))}
          <Milestone id="web" label="On the web" release={WEB_START} />
        </ol>
      </div>
    </main>
  );
}
