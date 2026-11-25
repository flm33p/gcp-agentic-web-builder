import type { APIRoute } from "astro";
import { proxyDataPlaneRequest } from "../../../../../lib/gcp-oidc.ts";

export const prerender = false;

export const GET: APIRoute = async ({ params, request }) => {
  const siteId = encodeURIComponent(params.site_id ?? "");
  const name = encodeURIComponent(params.name ?? "");
  return proxyDataPlaneRequest(
    `/api/v1/sites/${siteId}/collections/${name}`,
    request,
  );
};
