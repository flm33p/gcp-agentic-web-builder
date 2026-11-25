import type { APIRoute } from "astro";
import { proxyDataPlaneRequest } from "../../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const GET: APIRoute = async ({ params, request }) => {
  const siteId = encodeURIComponent(params.site_id ?? "");
  const assetId = encodeURIComponent(params.asset_id ?? "");
  return proxyDataPlaneRequest(
    `/api/v1/sites/${siteId}/media/${assetId}`,
    request,
  );
};
