/**
 * $0/month Multi-Cloud Hybrid Load Balancer (Cloudflare Worker)
 * Routes `portfolio.<domain>` across GCP Cloud Run (Astro SSR) and
 * Cloudflare Pages (Static Failover Mirror) with automatic failover.
 */
export default {
  async fetch(request, env) {
    const incomingUrl = new URL(request.url);
    const weightRaw = Number.parseInt(env.PORTFOLIO_GCP_WEIGHT ?? "50", 10);
    const gcpWeight = Number.isNaN(weightRaw)
      ? 50
      : Math.max(0, Math.min(100, weightRaw));

    const preferGcp = Math.random() * 100 < gcpWeight;
    const primaryOrigin = preferGcp ? "gcp-cloud-run" : "cloudflare-pages";
    const secondaryOrigin = preferGcp ? "cloudflare-pages" : "gcp-cloud-run";

    const tryOrigin = async (originKind) => {
      const baseOrigin =
        originKind === "gcp-cloud-run"
          ? env.GCP_ORIGIN
          : env.CLOUDFLARE_PAGES_ORIGIN;

      if (!baseOrigin) {
        throw new Error(`Missing origin configuration for ${originKind}`);
      }

      const targetUrl = new URL(
        incomingUrl.pathname + incomingUrl.search,
        baseOrigin,
      );
      if (originKind === "gcp-cloud-run" && targetUrl.pathname === "/") {
        targetUrl.searchParams.set("site", "portfolio");
      }

      const headers = new Headers(request.headers);
      headers.set("X-Forwarded-Host", incomingUrl.host);
      headers.set("X-Portfolio-LB-Origin", originKind);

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
      const timeoutId = setTimeout(() => controller.abort(), 3500);
      try {
        return await fetch(upstreamReq, { signal: controller.signal });
      } finally {
        clearTimeout(timeoutId);
      }
    };

    const decorateResponse = (resp, servedBy, failoverTriggered) => {
      const headers = new Headers(resp.headers);
      headers.set("X-Served-By", servedBy);
      headers.set("X-LB-Strategy", `weighted-${gcpWeight}-gcp`);
      headers.set("X-Failover-Triggered", failoverTriggered ? "true" : "false");
      return new Response(resp.body, {
        status: resp.status,
        statusText: resp.statusText,
        headers,
      });
    };

    try {
      const primaryResp = await tryOrigin(primaryOrigin);
      if (primaryResp.status < 500) {
        return decorateResponse(primaryResp, primaryOrigin, false);
      }
    } catch {
      // Fall through to secondary origin failover
    }

    const fallbackResp = await tryOrigin(secondaryOrigin);
    return decorateResponse(fallbackResp, secondaryOrigin, true);
  },
};
