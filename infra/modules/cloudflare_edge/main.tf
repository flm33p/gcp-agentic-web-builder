locals {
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
}

resource "cloudflare_workers_kv_namespace" "edge_mirror" {
  account_id = var.cloudflare_account_id
  title      = "${var.project_prefix}-edge-mirror-kv"
}

resource "cloudflare_workers_script" "portfolio_lb" {
  account_id = var.cloudflare_account_id
  name       = "${var.project_prefix}-portfolio-hybrid-lb"
  content    = file("${path.module}/worker/hybrid_lb.js")
  module     = true

  kv_namespace_binding {
    name         = "EDGE_MIRROR_KV"
    namespace_id = cloudflare_workers_kv_namespace.edge_mirror.id
  }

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
