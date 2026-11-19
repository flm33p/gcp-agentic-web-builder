output "edge_urls" {
  value = {
    portfolio_lb_url       = "https://portfolio.${var.cloudflare_domain}"
    portfolio_pages_origin = "https://${cloudflare_pages_project.portfolio_edge.subdomain}"
    admin_zero_trust_url   = "https://admin.${var.cloudflare_domain}"
    demo_isolated_url      = "https://demo-admin.${var.cloudflare_domain}"
    api_edge_url           = "https://api.${var.cloudflare_domain}"
    worker_script_name     = cloudflare_workers_script.portfolio_lb.name
  }
}
