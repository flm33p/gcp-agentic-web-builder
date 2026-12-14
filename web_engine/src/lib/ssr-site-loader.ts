import type { DesignTokens, LocaleCode, ResolveSiteResponse, SiteSpec } from "../types/openapi.ts";
import { DataPlaneClient, isProductionRuntime } from "./api-client.ts";
import { DESIGN_THEME_PRESETS } from "./design-tokens.ts";
import { buildBackendAuthHeaders, getServerBackendBaseUrl } from "./gcp-oidc.ts";
import { pickLocalizedText, t } from "./i18n.ts";
import { buildSiteSeoMeta, type SiteSeoMeta } from "./seo.ts";
import { resolveTenantFromRequest } from "./tenant.ts";

export interface SsrSitePageData {
  resolution: ResolveSiteResponse;
  resolvedSpec: SiteSpec | null;
  initialCollections: Record<string, Record<string, unknown>[]>;
  locale: LocaleCode;
  docTitle: string;
  docDesc: string;
  seo: SiteSeoMeta;
  maintenanceTokens: DesignTokens;
  hostLabel: string;
  queryKind: "root" | "subdomain" | "site_id";
  queryValue: string | null;
}

const MAINTENANCE_TOKENS: DesignTokens = {
  theme: "minimal",
  primary_color: DESIGN_THEME_PRESETS.minimal.primary_color,
  accent_color: DESIGN_THEME_PRESETS.minimal.accent_color,
  background_color: DESIGN_THEME_PRESETS.minimal.background_color,
  surface_color: DESIGN_THEME_PRESETS.minimal.surface_color,
  text_color: DESIGN_THEME_PRESETS.minimal.text_color,
  muted_color: DESIGN_THEME_PRESETS.minimal.muted_color,
  border_color: DESIGN_THEME_PRESETS.minimal.border_color,
  font_heading: DESIGN_THEME_PRESETS.minimal.font_heading,
  font_body: DESIGN_THEME_PRESETS.minimal.font_body,
  border_radius_px: DESIGN_THEME_PRESETS.minimal.border_radius_px,
  color_scheme: DESIGN_THEME_PRESETS.minimal.color_scheme,
  custom_css_vars: {},
};

export async function loadSsrSitePage(params: {
  request: Request;
  url: URL;
  response: { status: number; headers: Headers };
  siteIdOverride?: string;
}): Promise<SsrSitePageData> {
  const { request, url, response, siteIdOverride } = params;
  const runtimeEnv = (
    globalThis as { process?: { env?: Record<string, string | undefined> } }
  ).process?.env;

  const ssrBackendBaseUrl = getServerBackendBaseUrl({
    BACKEND_API_URL:
      runtimeEnv?.BACKEND_API_URL || import.meta.env.BACKEND_API_URL,
    PUBLIC_API_BASE_URL:
      runtimeEnv?.PUBLIC_API_BASE_URL || import.meta.env.PUBLIC_API_BASE_URL,
  });

  const publicBaseDomain =
    runtimeEnv?.PUBLIC_BASE_DOMAIN || import.meta.env.PUBLIC_BASE_DOMAIN;

  const requestHostHeader =
    request.headers.get("x-forwarded-host") ?? request.headers.get("host");

  const tenant = resolveTenantFromRequest(
    requestHostHeader,
    url.pathname,
    url.searchParams,
    request.headers.get("accept-language"),
    publicBaseDomain,
  );

  const client = new DataPlaneClient({
    baseUrl: ssrBackendBaseUrl,
    allowFallback: !isProductionRuntime(),
    authHeadersProvider: () => buildBackendAuthHeaders(ssrBackendBaseUrl),
  });

  const cleanOverride = siteIdOverride?.trim().toLowerCase() ?? "";
  const resolveParams = cleanOverride
    ? { siteId: cleanOverride }
    : tenant.source === "subdomain"
      ? { subdomain: tenant.subdomain }
      : tenant.siteId
        ? { siteId: tenant.siteId }
        : { root: true };

  const resolution = await client.resolvePublicSite(resolveParams);
  const resolvedSpec =
    resolution.found && !resolution.maintenance_mode
      ? resolution.site_spec
      : null;

  const initialCollections: Record<string, Record<string, unknown>[]> = {};
  if (resolvedSpec) {
    response.headers.set(
      "Cache-Control",
      "public, max-age=60, s-maxage=300, stale-while-revalidate=120",
    );
    response.headers.set("Vary", "Accept-Language");
    const colResults = await Promise.all(
      resolvedSpec.collections.map((col) =>
        client
          .fetchSiteCollection(resolvedSpec.site_id, col.collection_name, {
            limit: 50,
          })
          .then((res) => [col.collection_name, res.items] as const),
      ),
    );
    for (const [colName, items] of colResults) {
      initialCollections[colName] = items;
    }
  } else {
    response.status = 503;
    response.headers.set("Retry-After", "60");
    response.headers.set(
      "Cache-Control",
      "no-store, no-cache, must-revalidate",
    );
    response.headers.set("X-AWB-Maintenance", "true");
    response.headers.set("X-AWB-Maintenance-Reason", resolution.reason);
    response.headers.set("X-Robots-Tag", "noindex, nofollow");
  }

  const fallbackStatusTitle =
    resolution.reason === "not_found"
      ? t(null, tenant.locale, "not_found_doc_title")
      : resolution.reason === "root_unassigned"
        ? t(null, tenant.locale, "coming_soon_doc_title")
        : t(null, tenant.locale, "maintenance_doc_title");

  const page = resolvedSpec?.pages[0];
  const docTitle = resolvedSpec
    ? pickLocalizedText(page?.title_i18n, tenant.locale, resolvedSpec.subdomain)
    : resolution.site_title
      ? `${resolution.site_title} · ${fallbackStatusTitle}`
      : fallbackStatusTitle;
  const docDesc = resolvedSpec
    ? pickLocalizedText(page?.meta_description_i18n, tenant.locale, "")
    : t(null, tenant.locale, "maintenance_doc_desc");

  const queryKind: "root" | "subdomain" | "site_id" = cleanOverride
    ? "site_id"
    : tenant.source === "subdomain"
      ? "subdomain"
      : tenant.siteId
        ? "site_id"
        : "root";
  const queryValue = cleanOverride
    ? cleanOverride
    : queryKind === "subdomain"
      ? tenant.subdomain
      : queryKind === "site_id"
        ? tenant.siteId
        : null;
  const hostLabel =
    tenant.requestHost ||
    publicBaseDomain ||
    (cleanOverride ? `sites/${cleanOverride}` : "web-engine");

  const seo = buildSiteSeoMeta({
    requestHost: requestHostHeader ?? url.host,
    forwardedProto: request.headers.get("x-forwarded-proto"),
    pathname: url.pathname,
    title: docTitle,
    description: docDesc,
    locale: tenant.locale,
    spec: resolvedSpec,
  });

  return {
    resolution,
    resolvedSpec,
    initialCollections,
    locale: tenant.locale,
    docTitle,
    docDesc,
    seo,
    maintenanceTokens: MAINTENANCE_TOKENS,
    hostLabel,
    queryKind,
    queryValue,
  };
}
