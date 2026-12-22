import type { Metadata } from "next";
import { getI18n } from "@/lib/i18n/server";
import { LegalHeader } from "@/components/LegalPage";
import { releasedVersions } from "@/lib/releases";

const APP_STORE_URL = "https://apps.apple.com/app/id6805243295";

export async function generateMetadata(): Promise<Metadata> {
  const { t } = await getI18n();
  return { title: t.meta.changelogTitle, description: t.meta.changelogDescription };
}

/**
 * What changed in each App Store version, newest first, in the reader's
 * language. The words come from lib/releases.ts; a version shows up here once
 * it has a release month.
 */
export default async function ChangelogPage() {
  const i18n = await getI18n();
  const { t, f, locale } = i18n;

  return (
    <main className="min-h-dvh bg-bg text-fg">
      <div className="mx-auto max-w-2xl px-4 py-12 sm:px-6 sm:py-16">
        <LegalHeader title={t.common.changelog} authoritative="" />
        <p className="mt-4 text-[15px] leading-relaxed text-muted">{t.common.changelogIntro}</p>
        <a href={APP_STORE_URL} className="brut-btn brut-btn-accent brut-btn-arrow mt-6 inline-flex min-h-[48px] px-5">
          {t.common.getTheApp}
        </a>

        {releasedVersions().map((release) => (
          <section key={release.version} id={`v${release.version}`} className="mt-10 border-t border-rule pt-5">
            <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
              <h2 className="text-2xl font-semibold">{f(t.common.changelogVersion, { version: release.version })}</h2>
              <time dateTime={release.released} className="text-sm text-muted">
                {i18n.date(`${release.released}-01T12:00:00`, { month: "long", year: "numeric" })}
              </time>
            </div>
            <dl className="mt-4 space-y-4">
              {release.notes[locale].map((note) => (
                <div key={note.title}>
                  <dt className="font-semibold">{note.title}</dt>
                  <dd className="mt-1 text-[15px] leading-relaxed text-muted">{note.body}</dd>
                </div>
              ))}
            </dl>
          </section>
        ))}
      </div>
    </main>
  );
}
