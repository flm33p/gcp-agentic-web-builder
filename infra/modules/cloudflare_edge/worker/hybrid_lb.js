/**
 * $0/month Multi-Cloud Edge Router (Cloudflare Worker)
 * - Root `<domain>` & `www.<domain>`: direct proxy to `GCP_ORIGIN` (Cloud Run `awb-web-engine`).
 * - `studio.<domain>`: proxies to Private Admin Panel Cloud Run with proper Host header.
 * - `builder.<domain>`: proxies to Isolated Demo Panel Cloud Run with proper Host header.
 * - `*.<domain>`: dynamic wildcard proxy to `GCP_ORIGIN` forwarding `X-Forwarded-Host`.
 */
const DIRECT_PROXY_TIMEOUT_MS = 20000;
const AI_ACTION_PROXY_TIMEOUT_MS = 90000;

export function resolveProxyTimeoutMs(pathname) {
  if (
    /^\/api\/sites\/[^/]+\/ai-action(?:\/|$)/.test(pathname) ||
    /^\/api\/v1\/(?:sites\/[^/]+\/ai-action|admin\/)/.test(pathname)
  ) {
    return AI_ACTION_PROXY_TIMEOUT_MS;
  }
  return DIRECT_PROXY_TIMEOUT_MS;
}

export default {
  async fetch(request, env) {
    const incomingUrl = new URL(request.url);
    const hostname = incomingUrl.hostname.toLowerCase();
    const parts = hostname.split(".").filter(Boolean);
    const baseDomain = (env.PUBLIC_BASE_DOMAIN || "").trim().toLowerCase();

    const isRootHost = baseDomain
      ? hostname === baseDomain || hostname === `www.${baseDomain}`
      : parts.length <= 2 || parts[0] === "www";

    const subLabel = isRootHost
      ? ""
      : baseDomain && hostname.endsWith(`.${baseDomain}`)
        ? hostname.slice(0, -(baseDomain.length + 1))
        : (parts[0] || "");

    const forwardToOrigin = async (
      baseOrigin,
      originKind,
      timeoutMs = DIRECT_PROXY_TIMEOUT_MS,
    ) => {
      if (!baseOrigin) {
        throw new Error(`Missing origin configuration for ${originKind}`);
      }

      const targetUrl = new URL(
        incomingUrl.pathname + incomingUrl.search,
        baseOrigin,
      );

      const headers = new Headers(request.headers);
      headers.delete("host");
      headers.delete("x-awb-origin-verify");
      headers.set("X-Forwarded-Host", incomingUrl.host);
      headers.set("X-Portfolio-LB-Origin", originKind);
      if (env.ORIGIN_VERIFY_SECRET) {
        headers.set("X-AWB-Origin-Verify", env.ORIGIN_VERIFY_SECRET);
      }

      const upstreamReq = new Request(targetUrl.toString(), {
        method: request.method,
        headers,
        body:
          request.method === "GET" || request.method === "HEAD"
            ? undefined
            : request.body,
        redirect: "manual",
      });

      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), timeoutMs);
      try {
        return await fetch(upstreamReq, { signal: controller.signal });
      } finally {
        clearTimeout(timeoutId);
      }
    };

    const decorateResponse = (resp, servedBy, strategy) => {
      const headers = new Headers(resp.headers);
      headers.set("X-Served-By", servedBy);
      headers.set("X-LB-Strategy", strategy);
      headers.set("X-Failover-Triggered", "false");
      return new Response(resp.body, {
        status: resp.status,
        statusText: resp.statusText,
        headers,
      });
    };

    const buildErrorResponse = (err, servedBy, strategy) => {
      console.error("Origin proxy failure", {
        servedBy,
        strategy,
        detail: err instanceof Error ? err.message : String(err),
      });
      const isTimeout = err && err.name === "AbortError";
      const status = isTimeout ? 504 : 502;
      const body = JSON.stringify({
        error: isTimeout ? "origin_timeout" : "origin_unreachable",
        served_by: servedBy,
        strategy,
      });
      return new Response(body, {
        status,
        headers: {
          "Content-Type": "application/json; charset=UTF-8",
          "Cache-Control": "no-store",
          "Retry-After": "3",
          "X-Served-By": servedBy,
          "X-LB-Strategy": strategy,
          "X-Failover-Triggered": "false",
        },
      });
    };

    const proxyDirect = async (baseOrigin, servedBy, strategy) => {
      try {
        const resp = await forwardToOrigin(
          baseOrigin,
          servedBy,
          resolveProxyTimeoutMs(incomingUrl.pathname),
        );
        return decorateResponse(resp, servedBy, strategy);
      } catch (err) {
        return buildErrorResponse(err, servedBy, strategy);
      }
    };

    if (!isRootHost) {
      if (subLabel === "studio") {
        return proxyDirect(
          env.ADMIN_PANEL_ORIGIN,
          "gcp-cloud-run-admin",
          "direct-edge-proxy",
        );
      }

      if (subLabel === "builder") {
        return proxyDirect(
          env.DEMO_PANEL_ORIGIN,
          "gcp-cloud-run-demo-isolated",
          "direct-edge-proxy",
        );
      }

      return proxyDirect(
        env.GCP_ORIGIN,
        "gcp-cloud-run",
        "wildcard-subdomain",
      );
    }

    return proxyDirect(
      env.GCP_ORIGIN,
      "gcp-cloud-run",
      "direct-root-origin",
    );
  },
};
