locals {
  backend_host     = replace(var.backend_url, "https://", "")
  web_engine_host  = replace(var.web_engine_url, "https://", "")
  admin_panel_host = replace(var.admin_panel_url, "https://", "")
  demo_panel_host  = replace(var.demo_panel_url, "https://", "")

  dns_cnames = {
    "@"        = cloudflare_pages_project.portfolio_edge.subdomain
    www        = cloudflare_pages_project.portfolio_edge.subdomain
    admin      = local.admin_panel_host
    demo-admin = local.demo_panel_host
    repo       = local.web_engine_host
    comparador = local.web_engine_host
    noticias   = local.web_engine_host
  }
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
  content    = file("${path.module}/worker/hybrid_lb.js")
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
}

resource "cloudflare_workers_route" "portfolio_route" {
  zone_id     = var.cloudflare_zone_id
  pattern     = "${var.cloudflare_domain}/*"
  script_name = cloudflare_workers_script.portfolio_lb.name
}

resource "cloudflare_workers_route" "portfolio_www_route" {
  zone_id     = var.cloudflare_zone_id
  pattern     = "www.${var.cloudflare_domain}/*"
  script_name = cloudflare_workers_script.portfolio_lb.name
}

resource "cloudflare_workers_route" "subdomain_routes" {
  for_each    = toset(["admin", "demo-admin", "repo", "comparador", "noticias"])
  zone_id     = var.cloudflare_zone_id
  pattern     = "${each.value}.${var.cloudflare_domain}/*"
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
  name             = "${var.project_prefix}-admin-panel-access"
  domain           = "admin.${var.cloudflare_domain}"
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
