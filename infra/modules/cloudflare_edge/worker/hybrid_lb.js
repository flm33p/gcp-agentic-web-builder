/**
 * $0/month Multi-Cloud Edge Router & Hybrid Load Balancer (Cloudflare Worker)
 * - Root `<domain>` & `www.<domain>`: weighted LB + failover across GCP Cloud Run
 *   (`GCP_ORIGIN`) and Cloudflare Pages (`CLOUDFLARE_PAGES_ORIGIN`) for `portfolio`.
 * - `admin.<domain>`: proxies to Private Admin Panel Cloud Run with proper Host header.
 * - `demo-admin.<domain>`: proxies to Isolated Demo Panel Cloud Run with proper Host header.
 * - `repo.`, `comparador.`, `noticias.`: proxies to `GCP_ORIGIN` with target `site_id`.
 */
export default {
  async fetch(request, env) {
    const incomingUrl = new URL(request.url);
    const hostname = incomingUrl.hostname.toLowerCase();
    const firstLabel = hostname.split(".")[0];

    const forwardToOrigin = async (baseOrigin, originKind, defaultSiteId = null) => {
      if (!baseOrigin) {
        throw new Error(`Missing origin configuration for ${originKind}`);
      }

      const targetUrl = new URL(
        incomingUrl.pathname + incomingUrl.search,
        baseOrigin,
      );
      if (
        defaultSiteId &&
        ["/", "/es", "/es/", "/en", "/en/"].includes(targetUrl.pathname)
      ) {
        targetUrl.searchParams.set("site", defaultSiteId);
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

    const decorateResponse = (resp, servedBy, strategy, failoverTriggered) => {
      const headers = new Headers(resp.headers);
      headers.set("X-Served-By", servedBy);
      headers.set("X-LB-Strategy", strategy);
      headers.set("X-Failover-Triggered", failoverTriggered ? "true" : "false");
      return new Response(resp.body, {
        status: resp.status,
        statusText: resp.statusText,
        headers,
      });
    };

    if (firstLabel === "admin") {
      const resp = await forwardToOrigin(
        env.ADMIN_PANEL_ORIGIN,
        "gcp-cloud-run-admin",
      );
      return decorateResponse(resp, "gcp-cloud-run-admin", "direct-edge-proxy", false);
    }

    if (firstLabel === "demo-admin") {
      const resp = await forwardToOrigin(
        env.DEMO_PANEL_ORIGIN,
        "gcp-cloud-run-demo-isolated",
      );
      return decorateResponse(
        resp,
        "gcp-cloud-run-demo-isolated",
        "direct-edge-proxy",
        false,
      );
    }

    const siteMap = {
      repo: "repo-landing",
      comparador: "laptop-comparator",
      noticias: "ai-news",
    };
    if (Object.prototype.hasOwnProperty.call(siteMap, firstLabel)) {
      const resp = await forwardToOrigin(
        env.GCP_ORIGIN,
        "gcp-cloud-run",
        siteMap[firstLabel],
      );
      return decorateResponse(resp, "gcp-cloud-run", "multisite-subdomain", false);
    }

    const weightRaw = Number.parseInt(env.PORTFOLIO_GCP_WEIGHT ?? "50", 10);
    const gcpWeight = Number.isNaN(weightRaw)
      ? 50
      : Math.max(0, Math.min(100, weightRaw));
    const strategy = `weighted-${gcpWeight}-gcp`;

    const preferGcp = Math.random() * 100 < gcpWeight;
    const primaryOrigin = preferGcp ? "gcp-cloud-run" : "cloudflare-pages";
    const secondaryOrigin = preferGcp ? "cloudflare-pages" : "gcp-cloud-run";

    const tryPortfolioOrigin = (originKind) =>
      originKind === "gcp-cloud-run"
        ? forwardToOrigin(env.GCP_ORIGIN, originKind, "portfolio")
        : forwardToOrigin(env.CLOUDFLARE_PAGES_ORIGIN, originKind, null);

    try {
      const primaryResp = await tryPortfolioOrigin(primaryOrigin);
      if (primaryResp.status < 500) {
        return decorateResponse(primaryResp, primaryOrigin, strategy, false);
      }
    } catch {
      // Fall through to secondary origin failover
    }

    const fallbackResp = await tryPortfolioOrigin(secondaryOrigin);
    return decorateResponse(fallbackResp, secondaryOrigin, strategy, true);
  },
};
