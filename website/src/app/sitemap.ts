import type { MetadataRoute } from "next";
import { siteUrl } from "@/config/url";

export default function sitemap(): MetadataRoute.Sitemap {
  return ["", "/contact", "/privacy-policy", "/terms"].map((p) => ({ url: `${siteUrl}${p}` }));
}
