output "backend_service_name" {
  value = google_cloud_run_v2_service.backend.name
}

output "backend_url" {
  value = google_cloud_run_v2_service.backend.uri
}

output "backend_deterministic_url" {
  value = local.backend_deterministic_url
}

output "web_engine_url" {
  value = google_cloud_run_v2_service.web_engine.uri
}

output "admin_panel_url" {
  value = google_cloud_run_v2_service.admin_panel.uri
}

output "demo_panel_url" {
  value = google_cloud_run_v2_service.demo_admin_panel.uri
}
