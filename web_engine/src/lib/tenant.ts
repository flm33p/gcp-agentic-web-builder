import type { LocaleCode } from "../types/openapi.ts";

export interface ResolvedTenant {
  siteId: string | null;
  subdomain: string | null;
  locale: LocaleCode;
  source: "path" | "query" | "subdomain" | "hub";
}

const RESERVED_SUBDOMAINS = new Set(["www", "admin", "api", "app", "localhost"]);
const KNOWN_SITES = new Set([
  "portfolio",
  "repo-landing",
  "laptop-comparator",
  "ai-news",
]);

function normalizeLocale(raw: string | null | undefined): LocaleCode | null {
  if (!raw) return null;
  const lowered = raw.trim().toLowerCase();
  if (lowered === "en" || lowered.startsWith("en-")) return "en";
  if (lowered === "es" || lowered.startsWith("es-")) return "es";
  return null;
}

function extractSubdomainFromHost(hostHeader: string | null): string | null {
  if (!hostHeader) return null;
  const hostname = hostHeader.split(":")[0]?.trim().toLowerCase() ?? "";
  if (
    !hostname ||
    /^\d{1,3}(?:\.\d{1,3}){3}$/.test(hostname) ||
    hostname.endsWith(".run.app") ||
    hostname.endsWith(".pages.dev")
  ) {
    return null;
  }

  const parts = hostname.split(".").filter(Boolean);
  if (parts.length === 2 && parts[1] === "localhost") {
    const candidate = parts[0];
    return candidate && !RESERVED_SUBDOMAINS.has(candidate) ? candidate : null;
  }
  if (parts.length >= 3) {
    const candidate = parts[0];
    if (candidate && !RESERVED_SUBDOMAINS.has(candidate)) {
      return candidate;
    }
  }
  return null;
}

/**
 * Resolve target site_id/subdomain and locale from HTTP Host, URL pathname, and query params.
 * Supports:
 * 1. Explicit path `/sites/<site_id>` or `/en/sites/<site_id>`
 * 2. Query override `?site=<site_id>`
 * 3. Dynamic subdomain `portfolio.tudominio.com` or `portfolio.localhost:4321`
 * 4. Hub fallback when accessed via root apex domain
 */
export function resolveTenantFromRequest(
  hostHeader: string | null,
  pathname: string,
  searchParams: URLSearchParams,
  acceptLanguage?: string | null,
): ResolvedTenant {
  const cleanPath = pathname.replace(/\/+$/, "") || "/";
  const pathSegments = cleanPath.split("/").filter(Boolean);

  let locale: LocaleCode | null = normalizeLocale(searchParams.get("lang"));
  let effectiveSegments = [...pathSegments];

  if (effectiveSegments[0] === "en" || effectiveSegments[0] === "es") {
    locale = locale ?? (effectiveSegments[0] as LocaleCode);
    effectiveSegments = effectiveSegments.slice(1);
  }

  if (!locale && acceptLanguage) {
    for (const part of acceptLanguage.split(",")) {
      const detected = normalizeLocale(part.split(";")[0]);
      if (detected) {
        locale = detected;
        break;
      }
    }
  }

  const resolvedLocale: LocaleCode = locale ?? "es";

  // 1. Path `/sites/{site_id}`
  if (effectiveSegments[0] === "sites" && effectiveSegments[1]) {
    const siteId = effectiveSegments[1].trim().toLowerCase();
    return {
      siteId,
      subdomain: siteId,
      locale: resolvedLocale,
      source: "path",
    };
  }

  // 2. Explicit query `?site=...`
  const querySite = searchParams.get("site")?.trim().toLowerCase();
  if (querySite) {
    return {
      siteId: querySite,
      subdomain: querySite,
      locale: resolvedLocale,
      source: "query",
    };
  }

  // 3. Dynamic subdomain
  const sub = extractSubdomainFromHost(hostHeader);
  if (sub) {
    return {
      siteId: sub,
      subdomain: sub,
      locale: resolvedLocale,
      source: "subdomain",
    };
  }

  // 4. Optional single-segment site path `/<known-site>`
  if (effectiveSegments.length === 1 && KNOWN_SITES.has(effectiveSegments[0])) {
    const slug = effectiveSegments[0];
    return {
      siteId: slug,
      subdomain: slug,
      locale: resolvedLocale,
      source: "path",
    };
  }

  return {
    siteId: null,
    subdomain: null,
    locale: resolvedLocale,
    source: "hub",
  };
}
