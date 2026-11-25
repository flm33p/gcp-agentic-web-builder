import type { APIRoute } from "astro";
import { proxyDataPlaneRequest } from "../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const POST: APIRoute = async ({ params, request }) => {
  const siteId = encodeURIComponent(params.site_id ?? "");
  return proxyDataPlaneRequest(`/api/v1/sites/${siteId}/ai-action`, request);
};
