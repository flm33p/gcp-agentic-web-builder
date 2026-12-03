locals {
  backend_host     = replace(var.backend_url, "https://", "")
  web_engine_host  = replace(var.web_engine_url, "https://", "")
  admin_panel_host = replace(var.admin_panel_url, "https://", "")
  demo_panel_host  = replace(var.demo_panel_url, "https://", "")

  dns_cnames = {
    "@"     = local.web_engine_host
    www     = local.web_engine_host
    studio  = local.admin_panel_host
    builder = local.demo_panel_host
    "*"     = local.web_engine_host
  }

  hybrid_lb_worker_script = <<-EOT
/**
 * $0/month Multi-Cloud Edge Router (Cloudflare Worker)
 * - Root `<domain>` & `www.<domain>`: direct proxy to `GCP_ORIGIN` (Cloud Run `awb-web-engine`).
 * - `studio.<domain>`: proxies to Private Admin Panel Cloud Run with proper Host header.
 * - `builder.<domain>`: proxies to Isolated Demo Panel Cloud Run with proper Host header.
 * - `*.<domain>`: dynamic wildcard proxy to `GCP_ORIGIN` forwarding `X-Forwarded-Host`.
 * - Public GET/HEAD responses with `Cache-Control: public` are cached at Cloudflare Edge (`caches.default`).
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

const parseNormalizedLocale = (acceptLanguageHeader) => {
  const raw = (acceptLanguageHeader || "").toLowerCase();
  if (raw.includes("en") && !raw.startsWith("es")) {
    return "en";
  }
  return "es";
};

const isPublicCacheableRequest = (request, incomingUrl, isRootHost, subLabel) => {
  if (request.method !== "GET" && request.method !== "HEAD") {
    return false;
  }
  if (!isRootHost && (subLabel === "studio" || subLabel === "builder")) {
    return false;
  }
  const path = incomingUrl.pathname;
  if (
    path.includes("/ai-action") ||
    path.endsWith("/events") ||
    path === "/healthz"
  ) {
    return false;
  }
  if (request.headers.has("authorization") || request.headers.has("cookie")) {
    return false;
  }
  return true;
};

const buildEdgeCacheKey = (incomingUrl, request) => {
  const cacheUrl = new URL(incomingUrl.toString());
  if (!cacheUrl.pathname.includes("/media/")) {
    cacheUrl.searchParams.set(
      "__awb_lang",
      parseNormalizedLocale(request.headers.get("accept-language")),
    );
  }
  return new Request(cacheUrl.toString(), { method: "GET" });
};

const isCacheableOriginResponse = (resp) => {
  if (resp.status !== 200 && resp.status !== 302) {
    return false;
  }
  if (resp.headers.has("set-cookie")) {
    return false;
  }
  if ((resp.headers.get("x-awb-maintenance") || "").toLowerCase() === "true") {
    return false;
  }
  const cc = (resp.headers.get("cache-control") || "").toLowerCase();
  if (!cc.includes("public")) {
    return false;
  }
  if (cc.includes("no-store") || cc.includes("private") || cc.includes("no-cache")) {
    return false;
  }
  return true;
};

export default {
  async fetch(request, env, ctx) {
    const incomingUrl = new URL(request.url);
    const hostname = incomingUrl.hostname.toLowerCase();
    const parts = hostname.split(".").filter(Boolean);
    const baseDomain = (env.PUBLIC_BASE_DOMAIN || "").trim().toLowerCase();

    const isRootHost = baseDomain
      ? hostname === baseDomain || hostname === `www.$${baseDomain}`
      : parts.length <= 2 || parts[0] === "www";

    const subLabel = isRootHost
      ? ""
      : baseDomain && hostname.endsWith(`.$${baseDomain}`)
        ? hostname.slice(0, -(baseDomain.length + 1))
        : (parts[0] || "");

    const forwardToOrigin = async (
      baseOrigin,
      originKind,
      timeoutMs = DIRECT_PROXY_TIMEOUT_MS,
    ) => {
      if (!baseOrigin) {
        throw new Error(`Missing origin configuration for $${originKind}`);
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

    const decorateResponse = (resp, servedBy, strategy, cacheStatus = "BYPASS") => {
      const headers = new Headers(resp.headers);
      headers.set("X-Served-By", servedBy);
      headers.set("X-LB-Strategy", strategy);
      headers.set("X-Failover-Triggered", "false");
      headers.set("X-AWB-Edge-Cache", cacheStatus);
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
          "X-AWB-Edge-Cache": "BYPASS",
        },
      });
    };

    const proxyDirect = async (baseOrigin, servedBy, strategy, cacheAllowed = false) => {
      const edgeCache =
        cacheAllowed && typeof caches !== "undefined" && caches && caches.default
          ? caches.default
          : null;
      const cacheKey = edgeCache ? buildEdgeCacheKey(incomingUrl, request) : null;

      if (edgeCache && cacheKey) {
        try {
          const cachedResp = await edgeCache.match(cacheKey);
          if (cachedResp) {
            const hitHeaders = new Headers(cachedResp.headers);
            hitHeaders.set("X-Served-By", servedBy);
            hitHeaders.set("X-LB-Strategy", strategy);
            hitHeaders.set("X-Failover-Triggered", "false");
            hitHeaders.set("X-AWB-Edge-Cache", "HIT");
            return new Response(request.method === "HEAD" ? null : cachedResp.body, {
              status: cachedResp.status,
              statusText: cachedResp.statusText,
              headers: hitHeaders,
            });
          }
        } catch (cacheErr) {
          console.warn("Edge cache lookup failed", cacheErr);
        }
      }

      try {
        const resp = await forwardToOrigin(
          baseOrigin,
          servedBy,
          resolveProxyTimeoutMs(incomingUrl.pathname),
        );
        if (edgeCache && cacheKey && isCacheableOriginResponse(resp)) {
          const missResp = decorateResponse(resp, servedBy, strategy, "MISS");
          if (request.method === "GET") {
            const toStore = missResp.clone();
            const putPromise = edgeCache.put(cacheKey, toStore).catch((err) => {
              console.warn("Edge cache store failed", err);
            });
            if (ctx && typeof ctx.waitUntil === "function") {
              ctx.waitUntil(putPromise);
            } else {
              await putPromise;
            }
          }
          return missResp;
        }
        return decorateResponse(resp, servedBy, strategy, "BYPASS");
      } catch (err) {
        return buildErrorResponse(err, servedBy, strategy);
      }
    };

    const cacheAllowed = isPublicCacheableRequest(
      request,
      incomingUrl,
      isRootHost,
      subLabel,
    );

    if (!isRootHost) {
      if (subLabel === "studio") {
        return proxyDirect(
          env.ADMIN_PANEL_ORIGIN,
          "gcp-cloud-run-admin",
          "direct-edge-proxy",
          false,
        );
      }

      if (subLabel === "builder") {
        return proxyDirect(
          env.DEMO_PANEL_ORIGIN,
          "gcp-cloud-run-demo-isolated",
          "direct-edge-proxy",
          false,
        );
      }

      return proxyDirect(
        env.GCP_ORIGIN,
        "gcp-cloud-run",
        "wildcard-subdomain",
        cacheAllowed,
      );
    }

    return proxyDirect(
      env.GCP_ORIGIN,
      "gcp-cloud-run",
      "direct-root-origin",
      cacheAllowed,
    );
  },
};
EOT
}

resource "cloudflare_workers_script" "portfolio_lb" {
  account_id = var.cloudflare_account_id
  name       = "${var.project_prefix}-portfolio-hybrid-lb"
  content    = local.hybrid_lb_worker_script
  module     = true

  plain_text_binding {
    name = "GCP_ORIGIN"
    text = var.web_engine_url
  }

  plain_text_binding {
    name = "ADMIN_PANEL_ORIGIN"
    text = var.admin_panel_url
  }

  plain_text_binding {
    name = "DEMO_PANEL_ORIGIN"
    text = var.demo_panel_url
  }

  plain_text_binding {
    name = "PUBLIC_BASE_DOMAIN"
    text = var.cloudflare_domain
  }

  dynamic "secret_text_binding" {
    for_each = trimspace(var.origin_verify_secret) != "" ? [1] : []
    content {
      name = "ORIGIN_VERIFY_SECRET"
      text = var.origin_verify_secret
    }
  }
}

resource "cloudflare_workers_route" "portfolio_route" {
  zone_id     = var.cloudflare_zone_id
  pattern     = "${var.cloudflare_domain}/*"
  script_name = cloudflare_workers_script.portfolio_lb.name
}

resource "cloudflare_workers_route" "wildcard_subdomain_route" {
  zone_id     = var.cloudflare_zone_id
  pattern     = "*.${var.cloudflare_domain}/*"
  script_name = cloudflare_workers_script.portfolio_lb.name
}

resource "cloudflare_record" "subdomains" {
  for_each = local.dns_cnames
  zone_id  = var.cloudflare_zone_id
  name     = each.key
  type     = "CNAME"
  content  = each.value
  proxied  = true
  ttl      = 1
}

resource "cloudflare_zero_trust_access_application" "admin_panel" {
  account_id       = var.cloudflare_account_id
  name             = "${var.project_prefix}-studio-admin-access"
  domain           = "studio.${var.cloudflare_domain}"
  type             = "self_hosted"
  session_duration = "12h"
}

resource "cloudflare_zero_trust_access_policy" "admin_panel_allow" {
  count          = length(var.admin_allowed_emails) > 0 ? 1 : 0
  account_id     = var.cloudflare_account_id
  application_id = cloudflare_zero_trust_access_application.admin_panel.id
  name           = "Allow authorized admin emails"
  precedence     = 1
  decision       = "allow"

  include {
    email = var.admin_allowed_emails
  }
}
