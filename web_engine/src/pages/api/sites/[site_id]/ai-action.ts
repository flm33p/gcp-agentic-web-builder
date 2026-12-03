import type { APIRoute } from "astro";
import { sanitizePublicAIActionResponse } from "../../../../lib/api-client.ts";
import { proxyDataPlaneRequest } from "../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const POST: APIRoute = async ({ params, request }) => {
  const rawSiteId = params.site_id?.trim() ?? "";
  if (!rawSiteId) {
    return new Response(
      JSON.stringify({ error: "missing_site_id", message: "site_id is required." }),
      { status: 400, headers: { "Content-Type": "application/json; charset=utf-8" } },
    );
  }
  const siteId = encodeURIComponent(rawSiteId);
  const upstreamResp = await proxyDataPlaneRequest(
    `/api/v1/sites/${siteId}/ai-action`,
    request,
  );
  return sanitizePublicAIActionResponse(upstreamResp);
};
