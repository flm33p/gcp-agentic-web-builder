import type { LocaleCode, SiteSpec } from "../types/openapi.ts";

export interface SiteSeoMeta {
  canonicalUrl: string | null;
  ogTitle: string;
  ogDescription: string;
  ogLocale: string;
  ogSiteName: string;
  ogImage: string | null;
  twitterCard: "summary_large_image" | "summary";
}

function normalizeHost(rawHost: string | null | undefined): string {
  const first = (rawHost ?? "").split(",")[0]?.trim() ?? "";
  return first.replace(/[\r\n]/g, "");
}

export function resolveOrigin(
  requestHost: string | null | undefined,
  forwardedProto: string | null | undefined,
): string | null {
  const host = normalizeHost(requestHost);
  if (!host) return null;
  const hostNoPort = host.split(":")[0]?.toLowerCase() ?? "";
  const isLocal = hostNoPort === "localhost" || hostNoPort === "127.0.0.1";
  const protoHeader = (forwardedProto ?? "").split(",")[0]?.trim().toLowerCase();
  const proto = isLocal
    ? protoHeader === "https"
      ? "https"
      : "http"
    : "https";
  return `${proto}://${host}`;
}

export function buildSiteSeoMeta(params: {
  requestHost?: string | null;
  forwardedProto?: string | null;
  pathname?: string | null;
  title: string;
  description: string;
  locale: LocaleCode;
  spec?: SiteSpec | null;
}): SiteSeoMeta {
  const origin = resolveOrigin(params.requestHost, params.forwardedProto);
  const rawPath = (params.pathname ?? "/").trim() || "/";
  const normalizedPath = rawPath.startsWith("/") ? rawPath : `/${rawPath}`;
  const canonicalUrl = origin ? `${origin}${normalizedPath}` : null;

  const firstImage = params.spec?.media_catalogue.find((asset) =>
    asset.mime_type.toLowerCase().startsWith("image/"),
  );
  const ogImage =
    firstImage && params.spec
      ? origin
        ? `${origin}/api/sites/${params.spec.site_id}/media/${firstImage.asset_id}`
        : `/api/sites/${params.spec.site_id}/media/${firstImage.asset_id}`
      : null;

  const siteName =
    params.title.split(/\s+[—–|]\s+/)[0]?.trim() ||
    params.spec?.subdomain ||
    params.title;

  return {
    canonicalUrl,
    ogTitle: params.title,
    ogDescription: params.description,
    ogLocale: params.locale === "en" ? "en_US" : "es_ES",
    ogSiteName: siteName,
    ogImage,
    twitterCard: ogImage ? "summary_large_image" : "summary",
  };
}

// LCP preload candidate: only the first <img> of the first block (hero), never later media.
export function findHeroPreloadImageHref(
  spec: SiteSpec | null | undefined,
  locale: LocaleCode,
): string | null {
  const firstBlock = spec?.pages?.[0]?.blocks?.[0];
  if (!firstBlock) return null;
  const candidates = [
    firstBlock.html_i18n?.[locale],
    ...Object.values(firstBlock.html_i18n ?? {}),
  ];
  for (const html of candidates) {
    if (typeof html !== "string") continue;
    const src = html.match(/<img[^>]+src=["']([^"']+)["']/i)?.[1]?.trim() ?? "";
    if (
      src.startsWith("/api/sites/") ||
      src.startsWith("https://") ||
      src.startsWith("http://")
    ) {
      return src;
    }
  }
  return null;
}
