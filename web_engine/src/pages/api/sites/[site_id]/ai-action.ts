import type { APIRoute } from "astro";
import {
  sanitizePublicAIActionResponse,
  sanitizePublicAIActionSseStream,
} from "../../../../lib/api-client.ts";
import { jsonErrorResponse, proxyDataPlaneRequest } from "../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const POST: APIRoute = async ({ params, request }) => {
  const rawSiteId = params.site_id?.trim() ?? "";
  if (!rawSiteId) {
    return jsonErrorResponse(400, "missing_site_id", "site_id is required.");
  }
  const siteId = encodeURIComponent(rawSiteId);
  const wantsStream = (request.headers.get("accept") ?? "")
    .toLowerCase()
    .includes("text/event-stream");
  const upstreamPath = wantsStream
    ? `/api/v1/sites/${siteId}/ai-action/stream`
    : `/api/v1/sites/${siteId}/ai-action`;
  const upstreamResp = await proxyDataPlaneRequest(upstreamPath, request);
  return wantsStream
    ? sanitizePublicAIActionSseStream(upstreamResp)
    : sanitizePublicAIActionResponse(upstreamResp);
};
