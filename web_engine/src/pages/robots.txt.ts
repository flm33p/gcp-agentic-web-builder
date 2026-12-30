import type { APIRoute } from "astro";
import { buildRobotsTxt } from "../lib/robots.ts";
import { resolveOrigin } from "../lib/seo.ts";

export const prerender = false;

function handleRobots(request: Request, url: URL, headOnly: boolean): Response {
  const requestHostHeader =
    request.headers.get("x-forwarded-host") ?? request.headers.get("host");
  const origin = resolveOrigin(
    requestHostHeader ?? url.host,
    request.headers.get("x-forwarded-proto"),
  );
  const body = buildRobotsTxt(origin);
  return new Response(headOnly ? null : body, {
    status: 200,
    headers: {
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "public, max-age=3600, s-maxage=3600, stale-while-revalidate=600",
    },
  });
}

export const GET: APIRoute = ({ request, url }) =>
  handleRobots(request, url, false);

export const HEAD: APIRoute = ({ request, url }) =>
  handleRobots(request, url, true);
