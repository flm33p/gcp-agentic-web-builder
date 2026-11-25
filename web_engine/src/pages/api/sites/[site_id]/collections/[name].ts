import type { APIRoute } from "astro";
import { proxyDataPlaneRequest } from "../../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const GET: APIRoute = async ({ params, request }) => {
  const rawSiteId = params.site_id?.trim() ?? "";
  const rawName = params.name?.trim() ?? "";
  if (!rawSiteId || !rawName) {
    return new Response(
      JSON.stringify({
        error: "missing_parameters",
        message: "Both site_id and collection name are required.",
      }),
      { status: 400, headers: { "Content-Type": "application/json; charset=utf-8" } },
    );
  }
  const siteId = encodeURIComponent(rawSiteId);
  const name = encodeURIComponent(rawName);
  return proxyDataPlaneRequest(
    `/api/v1/sites/${siteId}/collections/${name}`,
    request,
  );
};
