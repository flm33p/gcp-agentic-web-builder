import type { APIRoute } from "astro";
import { proxyDataPlaneRequest } from "../../../lib/gcp-oidc.ts";

export const prerender = false;

export const GET: APIRoute = async ({ request }) =>
  proxyDataPlaneRequest("/api/v1/sites/resolve", request);
