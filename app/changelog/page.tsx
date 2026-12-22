import type { Metadata } from "next";
import { getI18n } from "@/lib/i18n/server";
import { LegalHeader } from "@/components/LegalPage";
import { WEB_START, releasedVersions, type Release } from "@/lib/releases";

const APP_STORE_URL = "https://apps.apple.com/app/id6805243295";

export async function generateMetadata(): Promise<Metadata> {
  const { t } = await getI18n();
  return { title: t.meta.changelogTitle, description: t.meta.changelogDescription };
}

type MilestoneProps = {
  id: string;
  label: string;
  release: Omit<Release, "version">;
  latest?: boolean;
  i18n: Awaited<ReturnType<typeof getI18n>>;
};

/** One point on the timeline. The newest one is filled in. */
function Milestone({ id, label, release, latest = false, i18n }: MilestoneProps) {
  return (
    <li id={id} className="relative scroll-mt-8 pb-12 pl-6 last:pb-0 sm:pl-9">
      <span
        aria-hidden
        className={`absolute -left-[7px] top-1 size-[13px] rounded-full border-2 border-accent ${latest ? "bg-accent" : "bg-bg"}`}
      />
      <p className="flex flex-wrap gap-x-3 text-sm text-muted">
        <span className="font-semibold text-fg">{label}</span>
        <time dateTime={release.released}>
          {i18n.date(`${release.released}-01T12:00:00`, { month: "long", year: "numeric" })}
        </time>
      </p>
      <h2 className="mt-2 text-2xl font-semibold">{release.headline[i18n.locale]}</h2>
      <dl className="mt-4 space-y-4">
        {release.notes[i18n.locale].map((note) => (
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
 * starts with the website, in the reader's language. The words come from lib/releases.ts; a version shows up here once
 * it has a release month.
 */
export default async function ChangelogPage() {
  const i18n = await getI18n();
  const { t, f } = i18n;

  return (
    <main className="min-h-dvh bg-bg text-fg">
      <div className="mx-auto max-w-2xl px-4 py-12 sm:px-6 sm:py-16">
        <LegalHeader title={t.common.changelog} authoritative="" />
        <p className="mt-4 text-[15px] leading-relaxed text-muted">{t.common.changelogIntro}</p>
        <a href={APP_STORE_URL} className="brut-btn brut-btn-accent brut-btn-arrow mt-6 inline-flex min-h-[48px] px-5">
          {t.common.getTheApp}
        </a>

        <ol className="mt-12 border-l border-line">
          {releasedVersions().map((release, i) => (
            <Milestone
              key={release.version}
              id={`v${release.version}`}
              label={f(t.common.changelogVersion, { version: release.version })}
              release={release}
              latest={i === 0}
              i18n={i18n}
            />
          ))}
          <Milestone id="web" label={t.common.changelogWeb} release={WEB_START} i18n={i18n} />
        </ol>
      </div>
    </main>
  );
}
