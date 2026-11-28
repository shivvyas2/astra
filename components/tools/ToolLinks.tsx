import Link from "next/link";
import { getI18n } from "@/lib/i18n/server";
import { languageForLocale } from "@/lib/i18n/config";
import { TOOLS, toolPath, type ToolLocale } from "@/lib/tools/paths";

/** Plain links under the landing page, so people and search engines both find the free tools. */
export async function ToolLinks() {
  const { t, locale } = await getI18n();
  const l = (languageForLocale(locale) === "english" ? "en" : locale) as ToolLocale;
  return (
    <section className="bg-bg px-5 py-12" aria-labelledby="free-tools">
      <div className="mx-auto max-w-3xl">
        <h2 id="free-tools" className="screen-eyebrow">{t.tools.free}</h2>
        <ul className="mt-4 grid gap-3 sm:grid-cols-3">
          {TOOLS.map((tool) => (
            <li key={tool}>
              <Link href={toolPath(tool, l)} className="brut-card brut-btn-arrow block p-5 text-lg font-semibold">
                {t.tools.nav[tool]}
              </Link>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
