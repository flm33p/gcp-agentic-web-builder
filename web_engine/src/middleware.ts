import { defineMiddleware } from "astro:middleware";
import { applySecurityHeaders } from "./lib/security-headers.ts";

export const onRequest = defineMiddleware(async (context, next) => {
  const runtimeEnv = (
    globalThis as { process?: { env?: Record<string, string | undefined> } }
  ).process?.env;
  const publicBaseDomain =
    runtimeEnv?.PUBLIC_BASE_DOMAIN || import.meta.env.PUBLIC_BASE_DOMAIN;

  const response = await next();
  return applySecurityHeaders(response, context.url.pathname, {
    publicBaseDomain,
  });
});
