/**
 * $0/month Multi-Cloud Edge Router & Hybrid Load Balancer (Cloudflare Worker)
 * - Root `<domain>` & `www.<domain>`: weighted LB + failover across GCP Cloud Run
 *   (`GCP_ORIGIN`) and Cloudflare Pages (`CLOUDFLARE_PAGES_ORIGIN`) for `portfolio`.
 * - `admin.<domain>`: proxies to Private Admin Panel Cloud Run with proper Host header.
 * - `demo-admin.<domain>`: proxies to Isolated Demo Panel Cloud Run with proper Host header.
 * - `repo.`, `comparador.`, `noticias.`: proxies to `GCP_ORIGIN` with target `site_id`.
 */
const DIRECT_PROXY_TIMEOUT_MS = 15000;
const PORTFOLIO_PRIMARY_TIMEOUT_MS = 8000;
const PORTFOLIO_FAILOVER_TIMEOUT_MS = 12000;

export default {
  async fetch(request, env) {
    const incomingUrl = new URL(request.url);
    const hostname = incomingUrl.hostname.toLowerCase();
    const firstLabel = hostname.split(".")[0];

    const forwardToOrigin = async (
      baseOrigin,
      originKind,
      defaultSiteId = null,
      timeoutMs = DIRECT_PROXY_TIMEOUT_MS,
    ) => {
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
      headers.delete("host");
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
      const timeoutId = setTimeout(() => controller.abort(), timeoutMs);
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

    const buildErrorResponse = (err, servedBy, strategy, failoverTriggered) => {
      console.error("Origin proxy failure", {
        servedBy,
        strategy,
        failoverTriggered,
        detail: err instanceof Error ? err.message : String(err),
      });
      const isTimeout = err && err.name === "AbortError";
      const status = isTimeout ? 504 : 502;
      const body = JSON.stringify({
        error: isTimeout ? "origin_timeout" : "origin_unreachable",
        served_by: servedBy,
        strategy,
        failover_triggered: failoverTriggered,
      });
      return new Response(body, {
        status,
        headers: {
          "Content-Type": "application/json; charset=UTF-8",
          "Cache-Control": "no-store",
          "Retry-After": "3",
          "X-Served-By": servedBy,
          "X-LB-Strategy": strategy,
          "X-Failover-Triggered": failoverTriggered ? "true" : "false",
        },
      });
    };

    const proxyDirect = async (
      baseOrigin,
      servedBy,
      strategy,
      defaultSiteId = null,
    ) => {
      try {
        const resp = await forwardToOrigin(
          baseOrigin,
          servedBy,
          defaultSiteId,
          DIRECT_PROXY_TIMEOUT_MS,
        );
        return decorateResponse(resp, servedBy, strategy, false);
      } catch (err) {
        return buildErrorResponse(err, servedBy, strategy, false);
      }
    };

    if (firstLabel === "admin") {
      return proxyDirect(
        env.ADMIN_PANEL_ORIGIN,
        "gcp-cloud-run-admin",
        "direct-edge-proxy",
      );
    }

    if (firstLabel === "demo-admin") {
      return proxyDirect(
        env.DEMO_PANEL_ORIGIN,
        "gcp-cloud-run-demo-isolated",
        "direct-edge-proxy",
      );
    }

    const siteMap = {
      repo: "repo-landing",
      comparador: "laptop-comparator",
      noticias: "ai-news",
    };
    if (Object.prototype.hasOwnProperty.call(siteMap, firstLabel)) {
      return proxyDirect(
        env.GCP_ORIGIN,
        "gcp-cloud-run",
        "multisite-subdomain",
        siteMap[firstLabel],
      );
    }

    const weightRaw = Number.parseInt(env.PORTFOLIO_GCP_WEIGHT ?? "50", 10);
    const gcpWeight = Number.isNaN(weightRaw)
      ? 50
      : Math.max(0, Math.min(100, weightRaw));
    const strategy = `weighted-${gcpWeight}-gcp`;

    const preferGcp = Math.random() * 100 < gcpWeight;
    const primaryOrigin = preferGcp ? "gcp-cloud-run" : "cloudflare-pages";
    const secondaryOrigin = preferGcp ? "cloudflare-pages" : "gcp-cloud-run";

    const canFailover = request.method === "GET" || request.method === "HEAD";

    const tryPortfolioOrigin = (originKind, timeoutMs) =>
      originKind === "gcp-cloud-run"
        ? forwardToOrigin(env.GCP_ORIGIN, originKind, "portfolio", timeoutMs)
        : forwardToOrigin(env.CLOUDFLARE_PAGES_ORIGIN, originKind, null, timeoutMs);

    try {
      const primaryResp = await tryPortfolioOrigin(
        primaryOrigin,
        PORTFOLIO_PRIMARY_TIMEOUT_MS,
      );
      const pagesEmpty404 =
        primaryOrigin === "cloudflare-pages" && primaryResp.status === 404;
      if ((primaryResp.status < 500 && !pagesEmpty404) || !canFailover) {
        return decorateResponse(primaryResp, primaryOrigin, strategy, false);
      }
      await primaryResp.body?.cancel?.();
    } catch (err) {
      if (!canFailover) {
        return buildErrorResponse(err, primaryOrigin, strategy, false);
      }
      // Fall through to secondary origin failover
    }

    try {
      const fallbackResp = await tryPortfolioOrigin(
        secondaryOrigin,
        PORTFOLIO_FAILOVER_TIMEOUT_MS,
      );
      return decorateResponse(fallbackResp, secondaryOrigin, strategy, true);
    } catch (err) {
      return buildErrorResponse(err, secondaryOrigin, strategy, true);
    }
  },
};
