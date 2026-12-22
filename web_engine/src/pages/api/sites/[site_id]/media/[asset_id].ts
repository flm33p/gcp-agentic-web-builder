import type { APIRoute } from "astro";
import { proxyMediaAssetRequest } from "../../../../../lib/media-proxy.ts";

export const prerender = false;

export const GET: APIRoute = async ({ params, request }) =>
  proxyMediaAssetRequest(params.site_id, params.asset_id, request);

export const HEAD: APIRoute = async ({ params, request }) =>
  proxyMediaAssetRequest(params.site_id, params.asset_id, request);
