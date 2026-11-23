locals {
  backend_host     = replace(var.backend_url, "https://", "")
  web_engine_host  = replace(var.web_engine_url, "https://", "")
  admin_panel_host = replace(var.admin_panel_url, "https://", "")
  demo_panel_host  = replace(var.demo_panel_url, "https://", "")

  dns_cnames = {
    "@"     = cloudflare_pages_project.portfolio_edge.subdomain
    www     = cloudflare_pages_project.portfolio_edge.subdomain
    studio  = local.admin_panel_host
    builder = local.demo_panel_host
    "*"     = local.web_engine_host
  }

  hybrid_lb_worker_script = <<-EOT
/**
 * $0/month Multi-Cloud Edge Router & Hybrid Load Balancer (Cloudflare Worker)
 * - Root `<domain>` & `www.<domain>`: weighted LB + failover across GCP Cloud Run
 *   (`GCP_ORIGIN`) and Cloudflare Pages (`CLOUDFLARE_PAGES_ORIGIN`) for the active root site.
 * - `studio.<domain>`: proxies to Private Admin Panel Cloud Run with proper Host header.
 * - `builder.<domain>`: proxies to Isolated Demo Panel Cloud Run with proper Host header.
 * - `*.<domain>`: dynamic wildcard proxy to `GCP_ORIGIN` forwarding `X-Forwarded-Host`.
 */
const DIRECT_PROXY_TIMEOUT_MS = 15000;
const PORTFOLIO_PRIMARY_TIMEOUT_MS = 8000;
const PORTFOLIO_FAILOVER_TIMEOUT_MS = 12000;

export default {
  async fetch(request, env) {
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

    const proxyDirect = async (baseOrigin, servedBy, strategy) => {
      try {
        const resp = await forwardToOrigin(
          baseOrigin,
          servedBy,
          DIRECT_PROXY_TIMEOUT_MS,
        );
        return decorateResponse(resp, servedBy, strategy, false);
      } catch (err) {
        return buildErrorResponse(err, servedBy, strategy, false);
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

    const weightRaw = Number.parseInt(env.PORTFOLIO_GCP_WEIGHT ?? "50", 10);
    const gcpWeight = Number.isNaN(weightRaw)
      ? 50
      : Math.max(0, Math.min(100, weightRaw));
    const strategy = `weighted-$${gcpWeight}-gcp`;

    const preferGcp = Math.random() * 100 < gcpWeight;
    const primaryOrigin = preferGcp ? "gcp-cloud-run" : "cloudflare-pages";
    const secondaryOrigin = preferGcp ? "cloudflare-pages" : "gcp-cloud-run";

    const canFailover = request.method === "GET" || request.method === "HEAD";

    const tryPortfolioOrigin = (originKind, timeoutMs) =>
      originKind === "gcp-cloud-run"
        ? forwardToOrigin(env.GCP_ORIGIN, originKind, timeoutMs)
        : forwardToOrigin(env.CLOUDFLARE_PAGES_ORIGIN, originKind, timeoutMs);

    try {
      const primaryResp = await tryPortfolioOrigin(
        primaryOrigin,
        PORTFOLIO_PRIMARY_TIMEOUT_MS,
      );
      const intentionalMaintenance =
        primaryOrigin === "gcp-cloud-run" &&
        primaryResp.status === 503 &&
        primaryResp.headers.get("X-AWB-Maintenance") === "true";
      const pagesEmpty404 =
        primaryOrigin === "cloudflare-pages" && primaryResp.status === 404;
      if (
        intentionalMaintenance ||
        (primaryResp.status < 500 && !pagesEmpty404) ||
        !canFailover
      ) {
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
EOT
}

resource "cloudflare_pages_project" "portfolio_edge" {
  account_id        = var.cloudflare_account_id
  name              = "${var.project_prefix}-portfolio-edge"
  production_branch = "main"

  build_config {
    build_command   = "npm run build"
    destination_dir = "dist"
    root_dir        = "web_engine"
  }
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
    name = "CLOUDFLARE_PAGES_ORIGIN"
    text = "https://${cloudflare_pages_project.portfolio_edge.subdomain}"
  }

  plain_text_binding {
    name = "PORTFOLIO_GCP_WEIGHT"
    text = tostring(var.portfolio_gcp_weight)
  }

  plain_text_binding {
    name = "PUBLIC_BASE_DOMAIN"
    text = var.cloudflare_domain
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
