output "alerts_topic_id" {
  value = google_pubsub_topic.alerts.id
}

output "monitoring_dashboard_id" {
  value = google_monitoring_dashboard.awb_observability.id
}
