import type { MetadataRoute } from "next";
import { CITIES } from "@/lib/tools/cities";
import { SITE, TOOL_LOCALES, TOOLS, toolPath } from "@/lib/tools/paths";

/** The pages worth finding: the landing page, the changelog, the legal pages and every free tool in every language. */
export default function sitemap(): MetadataRoute.Sitemap {
  const now = new Date();
  const alternates = (path: (l: (typeof TOOL_LOCALES)[number]) => string) => ({ languages: Object.fromEntries(TOOL_LOCALES.map((l) => [l, `${SITE}${path(l)}`])) });
  const tools = TOOLS.flatMap((tool) =>
    TOOL_LOCALES.map((l) => ({ url: `${SITE}${toolPath(tool, l)}`, lastModified: now, changeFrequency: tool === "panchang" ? ("daily" as const) : ("monthly" as const), priority: 0.9, alternates: alternates((x) => toolPath(tool, x)) })),
  );
  const cities = CITIES.flatMap((c) =>
    TOOL_LOCALES.map((l) => ({ url: `${SITE}${toolPath("panchang", l)}?city=${c.slug}`, lastModified: now, changeFrequency: "daily" as const, priority: 0.6, alternates: alternates((x) => `${toolPath("panchang", x)}?city=${c.slug}`) })),
  );
  return [
    { url: SITE, lastModified: now, changeFrequency: "weekly", priority: 1 },
    ...tools,
    ...cities,
    { url: `${SITE}/changelog`, lastModified: now, changeFrequency: "monthly", priority: 0.5 },
    { url: `${SITE}/privacy`, lastModified: now, changeFrequency: "yearly", priority: 0.2 },
    { url: `${SITE}/terms`, lastModified: now, changeFrequency: "yearly", priority: 0.2 },
  ];
}
