import type { APIRoute } from "astro";
import { jsonErrorResponse, proxyDataPlaneRequest } from "../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const POST: APIRoute = async ({ params, request }) => {
  const rawSiteId = params.site_id?.trim() ?? "";
  if (!rawSiteId) {
    return jsonErrorResponse(400, "missing_site_id", "site_id is required.");
  }
  const siteId = encodeURIComponent(rawSiteId);
  return proxyDataPlaneRequest(`/api/v1/sites/${siteId}/events`, request);
};
