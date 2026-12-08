import type { APIRoute } from "astro";
import { jsonErrorResponse, proxyDataPlaneRequest } from "../../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const GET: APIRoute = async ({ params, request }) => {
  const rawSiteId = params.site_id?.trim() ?? "";
  const rawName = params.name?.trim() ?? "";
  if (!rawSiteId || !rawName) {
    return jsonErrorResponse(
      400,
      "missing_parameters",
      "Both site_id and collection name are required.",
    );
  }
  const siteId = encodeURIComponent(rawSiteId);
  const name = encodeURIComponent(rawName);
  return proxyDataPlaneRequest(
    `/api/v1/sites/${siteId}/collections/${name}`,
    request,
  );
};
