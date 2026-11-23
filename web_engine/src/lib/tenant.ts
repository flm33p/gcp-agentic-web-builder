import type { LocaleCode } from "../types/openapi.ts";

export interface ResolvedTenant {
  siteId: string | null;
  subdomain: string | null;
  isRoot: boolean;
  requestHost: string | null;
  locale: LocaleCode;
  source: "path" | "query" | "subdomain" | "root";
}

const RESERVED_SUBDOMAINS = new Set([
  "www",
  "studio",
  "builder",
  "admin",
  "demo-admin",
  "api",
  "app",
  "localhost",
]);

function normalizeLocale(raw: string | null | undefined): LocaleCode | null {
  if (!raw) return null;
  const lowered = raw.trim().toLowerCase();
  if (lowered === "en" || lowered.startsWith("en-")) return "en";
  if (lowered === "es" || lowered.startsWith("es-")) return "es";
  return null;
}

function normalizeHost(hostHeader: string | null): string | null {
  if (!hostHeader) return null;
  const first = hostHeader.split(",")[0]?.trim() ?? "";
  const hostname = first.split(":")[0]?.trim().toLowerCase() ?? "";
  return hostname || null;
}

function extractSubdomainFromHost(
  hostHeader: string | null,
  baseDomain?: string | null,
): string | null {
  const hostname = normalizeHost(hostHeader);
  if (
    !hostname ||
    /^\d{1,3}(?:\.\d{1,3}){3}$/.test(hostname) ||
    hostname.startsWith("[") ||
    hostname.endsWith(".run.app") ||
    hostname.endsWith(".pages.dev")
  ) {
    return null;
  }

  const cleanBase = (baseDomain ?? "")
    .trim()
    .toLowerCase()
    .replace(/^https?:\/\//, "")
    .replace(/\/+$/, "");

  if (cleanBase) {
    if (hostname === cleanBase || hostname === `www.${cleanBase}`) {
      return null;
    }
    const suffix = `.${cleanBase}`;
    if (hostname.endsWith(suffix)) {
      const candidate = hostname.slice(0, -suffix.length);
      if (candidate && !RESERVED_SUBDOMAINS.has(candidate)) {
        return candidate;
      }
      return null;
    }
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
 * Resolve target site_id/subdomain/root and locale from HTTP Host, URL pathname, and query params.
 * Supports:
 * 1. Explicit path `/sites/<site_id>` or `/en/sites/<site_id>`
 * 2. Query override `?site=<site_id>`
 * 3. Dynamic wildcard subdomain `<subdominio>.flm33p.com` or `portfolio.localhost:4321`
 * 4. Root apex domain (`flm33p.com`, `www.flm33p.com`, Cloud Run `/` without path)
 */
export function resolveTenantFromRequest(
  hostHeader: string | null,
  pathname: string,
  searchParams: URLSearchParams,
  acceptLanguage?: string | null,
  baseDomain?: string | null,
): ResolvedTenant {
  const cleanPath = pathname.replace(/\/+$/, "") || "/";
  const pathSegments = cleanPath.split("/").filter(Boolean);
  const requestHost = normalizeHost(hostHeader);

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
      subdomain: null,
      isRoot: false,
      requestHost,
      locale: resolvedLocale,
      source: "path",
    };
  }

  // 2. Explicit query `?site=...`
  const querySite = searchParams.get("site")?.trim().toLowerCase();
  if (querySite) {
    return {
      siteId: querySite,
      subdomain: null,
      isRoot: false,
      requestHost,
      locale: resolvedLocale,
      source: "query",
    };
  }

  // 3. Dynamic wildcard subdomain
  const sub = extractSubdomainFromHost(hostHeader, baseDomain);
  if (sub) {
    return {
      siteId: null,
      subdomain: sub,
      isRoot: false,
      requestHost,
      locale: resolvedLocale,
      source: "subdomain",
    };
  }

  // 4. Root apex domain / direct Cloud Run `/`
  return {
    siteId: null,
    subdomain: null,
    isRoot: true,
    requestHost,
    locale: resolvedLocale,
    source: "root",
  };
}
