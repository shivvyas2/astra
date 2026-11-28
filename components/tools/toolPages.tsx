import type { Metadata } from "next";
import { headers } from "next/headers";
import { notFound } from "next/navigation";
import { KundliTool } from "@/components/tools/KundliTool";
import { MatchingTool } from "@/components/tools/MatchingTool";
import { cityName, PanchangView } from "@/components/tools/PanchangView";
import { ToolPage } from "@/components/tools/ToolPage";
import { i18nFor } from "@/lib/i18n/dictionaries";
import { resolveTimezone } from "@/lib/geo";
import { cityBySlug, DEFAULT_CITY, type City } from "@/lib/tools/cities";
import { panchangFor } from "@/lib/tools/panchang";
import { isTool, SITE, TOOL_LOCALES, toolPath, type Tool, type ToolLocale } from "@/lib/tools/paths";

type Search = Promise<{ city?: string }>;

/** The city for a panchang: one asked for, else where the visitor is, else Delhi. */
async function cityFor(slug: string | undefined, locale: ToolLocale): Promise<{ city: City | null; place: Pick<City, "lat" | "lng" | "timezone">; label: string }> {
  const asked = cityBySlug(slug);
  if (asked) return { city: asked, place: asked, label: cityName(asked, locale) };
  const h = await headers();
  const lat = Number(h.get("x-vercel-ip-latitude"));
  const lng = Number(h.get("x-vercel-ip-longitude"));
  const name = decodeURIComponent(h.get("x-vercel-ip-city") ?? "");
  if (name && Number.isFinite(lat) && Number.isFinite(lng) && (lat || lng)) {
    return { city: null, place: { lat, lng, timezone: resolveTimezone(lat, lng) }, label: name };
  }
  return { city: DEFAULT_CITY, place: DEFAULT_CITY, label: cityName(DEFAULT_CITY, locale) };
}

export async function toolMetadata(toolParam: string, locale: ToolLocale, search: Search): Promise<Metadata> {
  if (!isTool(toolParam)) return {};
  const tool: Tool = toolParam;
  const { t } = i18nFor(locale);
  const x = tool === "kundli" ? t.tools.kundli : tool === "kundli-matching" ? t.tools.matching : t.tools.panchang;
  const slug = tool === "panchang" ? (await search).city : undefined;
  const city = cityBySlug(slug);
  const cityText = city ? cityName(city, locale) : "";
  const query = city ? `?city=${city.slug}` : "";
  const title = x.metaTitle.replace("{city}", cityText).replace(/\s+:/, ":").replace("  ", " ");
  return {
    title,
    description: x.metaDescription.replace("{city}", cityText || (locale === "en" ? "your city" : "")),
    alternates: {
      canonical: `${SITE}${toolPath(tool, locale)}${query}`,
      languages: Object.fromEntries([...TOOL_LOCALES.map((l) => [l, `${SITE}${toolPath(tool, l)}${query}`]), ["x-default", `${SITE}${toolPath(tool, "en")}${query}`]]),
    },
    openGraph: { title, description: x.metaDescription.replace("{city}", cityText), url: `${SITE}${toolPath(tool, locale)}${query}`, siteName: "Astrya", locale: locale === "en" ? "en_IN" : `${locale}_IN` },
  };
}

export async function ToolRoute({ toolParam, locale, search }: { toolParam: string; locale: ToolLocale; search: Search }) {
  if (!isTool(toolParam)) notFound();
  const tool: Tool = toolParam;
  let body: React.ReactNode;
  if (tool === "kundli") body = <KundliTool />;
  else if (tool === "kundli-matching") body = <MatchingTool />;
  else {
    const { city, place, label } = await cityFor((await search).city, locale);
    const data = await panchangFor(place);
    body = data ? <PanchangView data={data} city={city} locale={locale} cityLabel={label} /> : null;
  }
  return <ToolPage tool={tool} locale={locale}>{body}</ToolPage>;
}
