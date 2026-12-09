output "backend_cloud_run_url" {
  description = "Public HTTPS URL of the FastAPI + FastMCP backend on Cloud Run."
  value       = module.gcp_cloud_run.backend_url
}

output "web_engine_cloud_run_url" {
  description = "Public HTTPS URL of the Astro + React multisite web engine on Cloud Run."
  value       = module.gcp_cloud_run.web_engine_url
}

output "admin_panel_private_url" {
  description = "URL #1 (Private Admin Panel SPA on Cloud Run)."
  value       = module.gcp_cloud_run.admin_panel_url
}

output "demo_panel_isolated_url" {
  description = "URL #2 (Isolated Demo Admin Panel SPA on Cloud Run inside demo-isolated-vpc)."
  value       = module.gcp_cloud_run.demo_panel_url
}

output "media_bucket_name" {
  description = "Private GCS bucket receiving direct V4 Signed URL uploads from Flutter Web."
  value       = module.gcp_storage.media_bucket_name
}

output "artifact_registry_repository" {
  description = "Docker repository URI in Artifact Registry."
  value       = module.gcp_secrets_registry.repository_uri
}

output "github_oidc_workload_identity_provider" {
  description = "Workload Identity Provider resource name for google-github-actions/auth."
  value       = module.gcp_iam_oidc.workload_identity_provider_name
}

output "github_cd_service_account_email" {
  description = "Keyless Service Account email impersonated by GitHub Actions via OIDC."
  value       = module.gcp_iam_oidc.github_cd_sa_email
}

output "mcp_client_service_account_email" {
  description = "Dedicated zero-privilege Service Account email impersonated by admins for MCP /mcp/ access."
  value       = module.gcp_iam_oidc.mcp_client_sa_email
}

output "budget_alerts_pubsub_topic" {
  description = "Pub/Sub topic receiving GCP billing budget and operational alerts."
  value       = module.gcp_ops.alerts_topic_id
}

output "alerts_dlq_pubsub_topic" {
  description = "Dead-letter Pub/Sub topic capturing undeliverable monitoring/budget alerts."
  value       = module.gcp_ops.alerts_dlq_topic_id
}

output "web_engine_uptime_check_id" {
  description = "Cloud Monitoring synthetic Uptime Check ID for awb-web-engine /healthz."
  value       = module.gcp_ops.web_engine_uptime_check_id
}

output "telegram_alerts_function_name" {
  description = "Cloud Function v2 name for decoupled Pub/Sub -> Telegram alerts when cloud_functions_alerts = true."
  value       = module.gcp_ops.telegram_alerts_function_name
}

output "grafana_reader_service_account_email" {
  description = "Least-privilege read-only Service Account for Grafana Cloud Free Tier data sources."
  value       = module.gcp_iam_oidc.grafana_reader_sa_email
}

output "monitoring_dashboard_id" {
  description = "Cloud Monitoring native observability dashboard resource ID."
  value       = module.gcp_ops.monitoring_dashboard_id
}

output "cloudflare_edge_urls" {
  description = "Custom domain URLs and hybrid Worker Load Balancer details when enable_cloudflare = true."
  value       = var.enable_cloudflare ? module.cloudflare_edge[0].edge_urls : null
}
