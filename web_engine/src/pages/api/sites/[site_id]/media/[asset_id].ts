import type { APIRoute } from "astro";
import { jsonErrorResponse, proxyDataPlaneRequest } from "../../../../../lib/gcp-oidc.ts";

export const prerender = false;

function handleMediaProxy(
  siteIdParam: string | undefined,
  assetIdParam: string | undefined,
  request: Request,
): Promise<Response> | Response {
  const rawSiteId = siteIdParam?.trim() ?? "";
  const rawAssetId = assetIdParam?.trim() ?? "";
  if (!rawSiteId || !rawAssetId) {
    return jsonErrorResponse(
      400,
      "missing_parameters",
      "Both site_id and asset_id are required.",
    );
  }
  const siteId = encodeURIComponent(rawSiteId);
  const assetId = encodeURIComponent(rawAssetId);
  return proxyDataPlaneRequest(
    `/api/v1/sites/${siteId}/media/${assetId}`,
    request,
  );
}

export const GET: APIRoute = async ({ params, request }) =>
  handleMediaProxy(params.site_id, params.asset_id, request);

export const HEAD: APIRoute = async ({ params, request }) =>
  handleMediaProxy(params.site_id, params.asset_id, request);
