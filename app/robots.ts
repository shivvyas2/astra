import type { MetadataRoute } from "next";
import { SITE } from "@/lib/tools/paths";

export default function robots(): MetadataRoute.Robots {
  return {
    rules: [{ userAgent: "*", allow: "/", disallow: ["/app", "/admin", "/api", "/auth", "/login", "/signup", "/verify-email", "/verify-phone"] }],
    sitemap: `${SITE}/sitemap.xml`,
    host: SITE,
  };
}
