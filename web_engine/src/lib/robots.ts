export function buildRobotsTxt(origin: string | null): string {
  const lines = [
    "User-agent: *",
    "Allow: /",
    "Disallow: /api/",
    "Disallow: /preview/",
  ];

  const cleanOrigin = (origin ?? "").trim().replace(/\/+$/, "");
  if (
    cleanOrigin &&
    (cleanOrigin.startsWith("https://") || cleanOrigin.startsWith("http://"))
  ) {
    lines.push("");
    lines.push(`Sitemap: ${cleanOrigin}/sitemap.xml`);
  }

  return `${lines.join("\n")}\n`;
}
