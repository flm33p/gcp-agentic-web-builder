output "edge_urls" {
  value = {
    portfolio_lb_url       = "https://${var.cloudflare_domain}"
    portfolio_www_url      = "https://www.${var.cloudflare_domain}"
    studio_admin_url       = "https://studio.${var.cloudflare_domain}"
    builder_demo_url       = "https://builder.${var.cloudflare_domain}"
    wildcard_sites_pattern = "https://*.${var.cloudflare_domain}"
    api_edge_url           = var.backend_url
    worker_script_name          = cloudflare_workers_script.portfolio_lb.name
    edge_mirror_kv_namespace_id = cloudflare_workers_kv_namespace.edge_mirror.id
    admin_access_aud            = cloudflare_zero_trust_access_application.admin_panel.aud
  }
}
