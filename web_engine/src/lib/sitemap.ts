import type { SiteSpec } from "../types/openapi.ts";

export interface SitemapUrlEntry {
  loc: string;
  lastmod?: string | null;
  changefreq?: string;
  priority?: string;
}

export function escapeXml(value: string): string {
  return value
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&apos;");
}

function normalizeIsoDate(raw: string | null | undefined): string | null {
  const trimmed = (raw ?? "").trim();
  if (!trimmed) return null;
  const parsed = Date.parse(trimmed);
  if (Number.isNaN(parsed)) return null;
  return new Date(parsed).toISOString().slice(0, 10);
}

export function buildSiteSitemapEntries(params: {
  origin: string | null;
  spec: SiteSpec | null;
}): SitemapUrlEntry[] {
  const { origin, spec } = params;
  if (!origin || !spec) {
    return [];
  }
  const cleanOrigin = origin.replace(/\/+$/, "");
  const lastmod = normalizeIsoDate(spec.published_at);
  return [
    {
      loc: `${cleanOrigin}/`,
      lastmod,
      changefreq: "weekly",
      priority: "1.0",
    },
  ];
}

export function buildSitemapXml(entries: SitemapUrlEntry[]): string {
  const lines: string[] = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
  ];

  for (const entry of entries) {
    lines.push("  <url>");
    lines.push(`    <loc>${escapeXml(entry.loc)}</loc>`);
    if (entry.lastmod) {
      lines.push(`    <lastmod>${escapeXml(entry.lastmod)}</lastmod>`);
    }
    if (entry.changefreq) {
      lines.push(`    <changefreq>${escapeXml(entry.changefreq)}</changefreq>`);
    }
    if (entry.priority) {
      lines.push(`    <priority>${escapeXml(entry.priority)}</priority>`);
    }
    lines.push("  </url>");
  }

  lines.push("</urlset>");
  return `${lines.join("\n")}\n`;
}
