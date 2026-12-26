import type { APIRoute } from "astro";
import { DataPlaneClient, isProductionRuntime } from "../lib/api-client.ts";
import { buildBackendAuthHeaders, getServerBackendBaseUrl } from "../lib/gcp-oidc.ts";
import { resolveOrigin } from "../lib/seo.ts";
import { buildSiteSitemapEntries, buildSitemapXml } from "../lib/sitemap.ts";
import { resolveTenantFromRequest } from "../lib/tenant.ts";

export const prerender = false;

async function handleSitemap(
  request: Request,
  url: URL,
  headOnly: boolean,
): Promise<Response> {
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
    "/",
    url.searchParams,
    request.headers.get("accept-language"),
    publicBaseDomain,
  );

  const client = new DataPlaneClient({
    baseUrl: ssrBackendBaseUrl,
    allowFallback: !isProductionRuntime(),
    authHeadersProvider: () => buildBackendAuthHeaders(ssrBackendBaseUrl),
  });

  const resolveParams =
    tenant.source === "subdomain"
      ? { subdomain: tenant.subdomain }
      : tenant.siteId
        ? { siteId: tenant.siteId }
        : { root: true };

  const resolution = await client.resolvePublicSite(resolveParams);
  if (!resolution.found || resolution.maintenance_mode || !resolution.site_spec) {
    return new Response(headOnly ? null : "Not Found", {
      status: 404,
      headers: {
        "Content-Type": "text/plain; charset=utf-8",
        "Cache-Control": "no-store",
        "X-Robots-Tag": "noindex, nofollow",
      },
    });
  }

  const origin = resolveOrigin(
    requestHostHeader ?? url.host,
    request.headers.get("x-forwarded-proto"),
  );
  const xml = buildSitemapXml(
    buildSiteSitemapEntries({
      origin,
      spec: resolution.site_spec,
    }),
  );

  return new Response(headOnly ? null : xml, {
    status: 200,
    headers: {
      "Content-Type": "application/xml; charset=utf-8",
      "Cache-Control": "public, max-age=3600, s-maxage=3600, stale-while-revalidate=600",
    },
  });
}

export const GET: APIRoute = async ({ request, url }) =>
  handleSitemap(request, url, false);

export const HEAD: APIRoute = async ({ request, url }) =>
  handleSitemap(request, url, true);
