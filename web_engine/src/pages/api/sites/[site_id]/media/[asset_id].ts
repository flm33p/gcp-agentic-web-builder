import type { APIRoute } from "astro";
import { proxyDataPlaneRequest } from "../../../../../lib/gcp-oidc.ts";

export const prerender = false;

function handleMediaProxy(
  siteIdParam: string | undefined,
  assetIdParam: string | undefined,
  request: Request,
): Promise<Response> | Response {
  const rawSiteId = siteIdParam?.trim() ?? "";
  const rawAssetId = assetIdParam?.trim() ?? "";
  if (!rawSiteId || !rawAssetId) {
    return new Response(
      JSON.stringify({
        error: "missing_parameters",
        message: "Both site_id and asset_id are required.",
      }),
      { status: 400, headers: { "Content-Type": "application/json; charset=utf-8" } },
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
