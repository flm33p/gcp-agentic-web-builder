output "backend_sa_email" {
  value = google_service_account.backend.email
}

output "web_engine_sa_email" {
  value = google_service_account.web_engine.email
}

output "admin_panel_sa_email" {
  value = google_service_account.admin_panel.email
}

output "demo_panel_sa_email" {
  value = google_service_account.demo_panel.email
}

output "scheduler_sa_email" {
  value = google_service_account.scheduler.email
}

output "mcp_client_sa_email" {
  value = google_service_account.mcp_client.email
}

output "github_cd_sa_email" {
  value = google_service_account.github_cd.email
}

output "workload_identity_provider_name" {
  value = google_iam_workload_identity_pool_provider.github_oidc.name
}

output "grafana_reader_sa_email" {
  value = google_service_account.grafana_reader.email
}
