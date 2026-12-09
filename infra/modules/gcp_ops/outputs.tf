output "alerts_topic_id" {
  value = google_pubsub_topic.alerts.id
}

output "alerts_dlq_topic_id" {
  value = google_pubsub_topic.alerts_dlq.id
}

output "web_engine_uptime_check_id" {
  value = try(google_monitoring_uptime_check_config.web_engine_healthz[0].uptime_check_id, null)
}

output "telegram_alerts_function_name" {
  value = try(google_cloudfunctions2_function.telegram_alerts[0].name, null)
}

output "monitoring_dashboard_id" {
  value = google_monitoring_dashboard.awb_observability.id
}
