/**
 * The free tools: no account, a page per language, made to be found. Each
 * ends with an invitation to the full reading. Client-safe.
 */
export const TOOLS = ["kundli", "kundli-matching", "panchang"] as const;
export type Tool = (typeof TOOLS)[number];
export const TOOL_LOCALES = ["en", "hi", "gu"] as const;
export type ToolLocale = (typeof TOOL_LOCALES)[number];

export const isTool = (v: unknown): v is Tool => (TOOLS as readonly unknown[]).includes(v);

export const toolPath = (tool: Tool, locale: ToolLocale) => (locale === "en" ? `/${tool}` : `/${locale}/${tool}`);

/** The English pages, which have no prefix and are always in English. */
export const TOOL_PATHS = TOOLS.map((t) => `/${t}`);

export const SITE = "https://astra.shivvyas.com";
