import type { APIRoute } from "astro";
import { proxyDataPlaneRequest } from "../../../../../lib/gcp-oidc.ts";
import { proxyMediaAssetRequest } from "../../../../../lib/media-proxy.ts";

export const prerender = false;

export const GET: APIRoute = async ({ params, request }) =>
  proxyMediaAssetRequest(params.site_id, params.asset_id, request, {
    proxyImpl: proxyDataPlaneRequest,
  });

export const HEAD: APIRoute = async ({ params, request }) =>
  proxyMediaAssetRequest(params.site_id, params.asset_id, request, {
    proxyImpl: proxyDataPlaneRequest,
  });
