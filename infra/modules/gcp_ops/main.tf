data "google_project" "current" {
  project_id = var.project_id
}

resource "google_pubsub_topic" "alerts" {
  project = var.project_id
  name    = "${var.project_prefix}-budget-and-ops-alerts"
  labels  = var.labels
}

resource "google_pubsub_topic" "alerts_dlq" {
  project = var.project_id
  name    = "${var.project_prefix}-budget-and-ops-alerts-dlq"
  labels  = var.labels
}

resource "google_pubsub_subscription" "alerts_dlq_pull" {
  project = var.project_id
  name    = "${var.project_prefix}-alerts-dlq-pull"
  topic   = google_pubsub_topic.alerts_dlq.id
  labels  = var.labels

  message_retention_duration = "604800s"
}

resource "google_pubsub_topic_iam_member" "pubsub_dlq_publisher" {
  project = var.project_id
  topic   = google_pubsub_topic.alerts_dlq.name
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

resource "google_pubsub_topic_iam_member" "monitoring_publisher" {
  project    = var.project_id
  topic      = google_pubsub_topic.alerts.name
  role       = "roles/pubsub.publisher"
  member     = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-monitoring-notification.iam.gserviceaccount.com"
  depends_on = [google_monitoring_notification_channel.pubsub_alerts]
}

resource "google_service_account_iam_member" "pubsub_push_oidc_token_creator" {
  count              = var.cloud_functions_alerts ? 0 : 1
  service_account_id = "projects/${var.project_id}/serviceAccounts/${var.scheduler_sa_email}"
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
  depends_on         = [google_pubsub_topic.alerts]
}

resource "google_pubsub_subscription" "alerts_to_backend_telegram" {
  count   = var.cloud_functions_alerts ? 0 : 1
  project = var.project_id
  name    = "${var.project_prefix}-alerts-to-telegram-push"
  topic   = google_pubsub_topic.alerts.id
  labels  = var.labels

  ack_deadline_seconds       = 30
  message_retention_duration = "604800s"

  push_config {
    push_endpoint = "${var.backend_url}/api/v1/admin/ops/monitoring-alert"

    oidc_token {
      service_account_email = var.scheduler_sa_email
      audience              = var.backend_url
    }
  }

  dead_letter_policy {
    dead_letter_topic     = google_pubsub_topic.alerts_dlq.id
    max_delivery_attempts = 5
  }

  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }

  depends_on = [
    google_service_account_iam_member.pubsub_push_oidc_token_creator,
    google_pubsub_topic_iam_member.pubsub_dlq_publisher,
  ]
}

resource "google_pubsub_subscription_iam_member" "pubsub_dlq_subscriber" {
  count        = var.cloud_functions_alerts ? 0 : 1
  project      = var.project_id
  subscription = google_pubsub_subscription.alerts_to_backend_telegram[0].name
  role         = "roles/pubsub.subscriber"
  member       = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

resource "google_cloud_scheduler_job" "sync_dispatcher" {
  project     = var.project_id
  region      = var.region
  name        = "${var.project_prefix}-sync-dispatcher"
  description = "Single $0/month hourly Cloud Scheduler dispatcher for due sync_sources surgical patches."
  schedule    = var.scheduler_cron
  time_zone   = "UTC"

  http_target {
    http_method = "POST"
    uri         = "${var.backend_url}/api/v1/admin/sync/dispatch"
    body        = base64encode(jsonencode({}))
    headers = {
      "Content-Type" = "application/json"
    }

    oidc_token {
      service_account_email = var.scheduler_sa_email
      audience              = var.backend_url
    }
  }
}

resource "google_logging_metric" "backend_http_500" {
  project     = var.project_id
  name        = "${var.project_prefix}_backend_http_500_count"
  description = "Counts HTTP 5xx responses emitted by the Cloud Run backend (including Chaos trigger-500)."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"${var.backend_service_name}\" AND httpRequest.status>=500"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_monitoring_notification_channel" "pubsub_alerts" {
  project      = var.project_id
  display_name = "Pub/Sub Ops & Billing Alerts -> Telegram"
  type         = "pubsub"

  labels = {
    topic = google_pubsub_topic.alerts.id
  }
}

resource "google_monitoring_alert_policy" "backend_500_alert" {
  project      = var.project_id
  display_name = "${var.project_prefix} Backend HTTP 500 Alert (Chaos & Ops)"
  combiner     = "OR"
  enabled      = true

  conditions {
    display_name = "Cloud Run Backend 5xx spike"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.backend_http_500.name}\" AND resource.type=\"cloud_run_revision\""
      duration        = var.alert_5xx_duration
      comparison      = "COMPARISON_GT"
      threshold_value = var.alert_5xx_threshold

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_DELTA"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.pubsub_alerts.id]

  alert_strategy {
    auto_close = "1800s"
  }
}

resource "google_billing_budget" "free_tier_guardrail" {
  count           = var.enable_billing_budget && var.billing_account_id != "" ? 1 : 0
  billing_account = var.billing_account_id
  display_name    = "${var.project_prefix}-free-tier-guardrail"

  budget_filter {
    projects = ["projects/${var.project_id}"]
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = tostring(var.monthly_budget_amount_usd)
    }
  }

  threshold_rules {
    threshold_percent = 0.1
    spend_basis       = "CURRENT_SPEND"
  }
  threshold_rules {
    threshold_percent = 0.5
    spend_basis       = "CURRENT_SPEND"
  }
  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "CURRENT_SPEND"
  }
  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }

  all_updates_rule {
    pubsub_topic                   = google_pubsub_topic.alerts.id
    disable_default_iam_recipients = false
  }
}

# ------------------------------------------------------------------------------
# Log-Based Metrics (Cookieless Telemetry & SRE Signals — $0/month Free Tier)
# ------------------------------------------------------------------------------

resource "google_logging_metric" "ai_actions_count" {
  project     = var.project_id
  name        = "${var.project_prefix}_ai_actions_count"
  description = "Counts public Data Plane AI actions emitted via structured JSON logs."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"${var.backend_service_name}\" AND jsonPayload.event_type=\"ai_action\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_logging_metric" "downloads_count" {
  project     = var.project_id
  name        = "${var.project_prefix}_downloads_count"
  description = "Counts visitor downloads (PDF, .tex, media assets) emitted via structured JSON logs."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"${var.backend_service_name}\" AND jsonPayload.event_type=\"download\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_logging_metric" "guardrail_blocks_count" {
  project     = var.project_id
  name        = "${var.project_prefix}_guardrail_blocks_count"
  description = "Counts Data Plane prompt-injection and scope guardrail blocks."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"${var.backend_service_name}\" AND jsonPayload.event_type=\"guardrail_blocked\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_logging_metric" "rate_limit_429_count" {
  project     = var.project_id
  name        = "${var.project_prefix}_rate_limit_429_count"
  description = "Counts HTTP 429 rate-limit blocks across Cloud Run backend."
  filter      = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"${var.backend_service_name}\" AND (httpRequest.status=429 OR jsonPayload.event_type=\"rate_limited\")"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_logging_metric" "ai_action_latency_ms" {
  project         = var.project_id
  name            = "${var.project_prefix}_ai_action_latency_ms"
  description     = "Distribution of AI action latencies in milliseconds."
  filter          = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"${var.backend_service_name}\" AND jsonPayload.event_type=\"ai_action\" AND jsonPayload.latency_ms>=0"
  value_extractor = "EXTRACT(jsonPayload.latency_ms)"

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "DISTRIBUTION"
    unit        = "ms"
  }

  bucket_options {
    exponential_buckets {
      num_finite_buckets = 16
      growth_factor      = 2.0
      scale              = 25.0
    }
  }
}

# ------------------------------------------------------------------------------
# SRE Alert Policies (429 Rate Limit Spikes & AI Latency -> Pub/Sub -> Telegram)
# ------------------------------------------------------------------------------

resource "google_monitoring_alert_policy" "backend_429_alert" {
  project      = var.project_id
  display_name = "${var.project_prefix} Backend HTTP 429 Rate Limit Spike"
  combiner     = "OR"
  enabled      = true

  conditions {
    display_name = "Cloud Run Backend 429 rate-limit spike"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.rate_limit_429_count.name}\" AND resource.type=\"cloud_run_revision\""
      duration        = var.alert_429_duration
      comparison      = "COMPARISON_GT"
      threshold_value = var.alert_429_threshold

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_DELTA"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.pubsub_alerts.id]

  alert_strategy {
    auto_close = "1800s"
  }
}

resource "google_monitoring_alert_policy" "ai_latency_alert" {
  project      = var.project_id
  display_name = "${var.project_prefix} AI Action High p95 Latency"
  combiner     = "OR"
  enabled      = true

  conditions {
    display_name = "AI action p95 latency exceeded"
    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.ai_action_latency_ms.name}\" AND resource.type=\"cloud_run_revision\""
      duration        = var.alert_ai_latency_duration
      comparison      = "COMPARISON_GT"
      threshold_value = var.alert_ai_latency_ms

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_PERCENTILE_95"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.pubsub_alerts.id]

  alert_strategy {
    auto_close = "1800s"
  }
}

# ------------------------------------------------------------------------------
# Synthetic Uptime Check for awb-web-engine ($0/month Always Free Tier)
# ------------------------------------------------------------------------------

resource "google_monitoring_uptime_check_config" "web_engine_healthz" {
  count        = var.enable_uptime_check && trimspace(var.web_engine_uptime_host) != "" ? 1 : 0
  project      = var.project_id
  display_name = "${var.project_prefix}-web-engine-healthz-uptime"
  timeout      = "10s"
  period       = "300s"

  http_check {
    path         = var.web_engine_uptime_path
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = trimspace(var.web_engine_uptime_host)
    }
  }
}

resource "google_monitoring_alert_policy" "web_engine_uptime_alert" {
  count        = var.enable_uptime_check && trimspace(var.web_engine_uptime_host) != "" ? 1 : 0
  project      = var.project_id
  display_name = "${var.project_prefix} Web Engine Uptime Check Failed"
  combiner     = "OR"
  enabled      = true

  conditions {
    display_name = "Web Engine /healthz probe failing across multiple regions"
    condition_threshold {
      filter          = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" AND resource.type=\"uptime_url\" AND metric.labels.check_id=\"${google_monitoring_uptime_check_config.web_engine_healthz[0].uptime_check_id}\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 1

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_NEXT_OLDER"
        cross_series_reducer = "REDUCE_COUNT_FALSE"
        group_by_fields      = ["resource.label.*"]
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.pubsub_alerts.id]

  alert_strategy {
    auto_close = "1800s"
  }
}

# ------------------------------------------------------------------------------
# Optional Standalone Cloud Function v2 for Pub/Sub -> Telegram Alerts
# ------------------------------------------------------------------------------

resource "google_service_account" "alerts_function" {
  count        = var.cloud_functions_alerts ? 1 : 0
  project      = var.project_id
  account_id   = "${var.project_prefix}-alerts-fn"
  display_name = "AWB Standalone Telegram Alerts Cloud Function"
}

resource "google_project_iam_member" "alerts_function_logs" {
  count   = var.cloud_functions_alerts ? 1 : 0
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.alerts_function[0].email}"
}

resource "google_secret_manager_secret" "telegram_bot_token" {
  count     = var.cloud_functions_alerts ? 1 : 0
  project   = var.project_id
  secret_id = "${var.project_prefix}-alerts-telegram-bot-token"
  labels    = var.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret" "telegram_chat_id" {
  count     = var.cloud_functions_alerts ? 1 : 0
  project   = var.project_id
  secret_id = "${var.project_prefix}-alerts-telegram-chat-id"
  labels    = var.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_iam_member" "alerts_fn_bot_token_accessor" {
  count     = var.cloud_functions_alerts ? 1 : 0
  project   = var.project_id
  secret_id = google_secret_manager_secret.telegram_bot_token[0].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.alerts_function[0].email}"
}

resource "google_secret_manager_secret_iam_member" "alerts_fn_chat_id_accessor" {
  count     = var.cloud_functions_alerts ? 1 : 0
  project   = var.project_id
  secret_id = google_secret_manager_secret.telegram_chat_id[0].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.alerts_function[0].email}"
}

data "archive_file" "telegram_alerts_zip" {
  count       = var.cloud_functions_alerts ? 1 : 0
  type        = "zip"
  source_dir  = "${path.module}/functions/telegram_alerts"
  output_path = "${path.module}/functions/.build/telegram_alerts.zip"
}

resource "google_storage_bucket_object" "telegram_alerts_source" {
  count  = var.cloud_functions_alerts ? 1 : 0
  name   = "functions/telegram-alerts-${data.archive_file.telegram_alerts_zip[0].output_md5}.zip"
  bucket = var.media_bucket_name
  source = data.archive_file.telegram_alerts_zip[0].output_path
}

resource "google_cloudfunctions2_function" "telegram_alerts" {
  count       = var.cloud_functions_alerts ? 1 : 0
  project     = var.project_id
  name        = "${var.project_prefix}-telegram-alerts"
  location    = var.region
  description = "Decoupled Cloud Function v2 forwarding Pub/Sub alerts to Telegram independently of awb-backend."
  labels      = var.labels

  build_config {
    runtime     = "python312"
    entry_point = "handle_pubsub_alert"

    source {
      storage_source {
        bucket = var.media_bucket_name
        object = google_storage_bucket_object.telegram_alerts_source[0].name
      }
    }
  }

  service_config {
    min_instance_count             = 0
    max_instance_count             = 2
    available_memory               = "256M"
    timeout_seconds                = 30
    ingress_settings               = "ALLOW_INTERNAL_ONLY"
    all_traffic_on_latest_revision = true
    service_account_email          = google_service_account.alerts_function[0].email

    secret_environment_variables {
      key        = "TELEGRAM_BOT_TOKEN"
      project_id = var.project_id
      secret     = google_secret_manager_secret.telegram_bot_token[0].secret_id
      version    = "latest"
    }

    secret_environment_variables {
      key        = "TELEGRAM_CHAT_ID"
      project_id = var.project_id
      secret     = google_secret_manager_secret.telegram_chat_id[0].secret_id
      version    = "latest"
    }
  }

  event_trigger {
    trigger_region        = var.region
    event_type            = "google.cloud.pubsub.topic.v1.messagePublished"
    pubsub_topic          = google_pubsub_topic.alerts.id
    retry_policy          = "RETRY_POLICY_RETRY"
    service_account_email = google_service_account.alerts_function[0].email
  }

  depends_on = [
    google_project_iam_member.alerts_function_logs,
    google_secret_manager_secret_iam_member.alerts_fn_bot_token_accessor,
    google_secret_manager_secret_iam_member.alerts_fn_chat_id_accessor,
  ]
}

# ------------------------------------------------------------------------------
# Native Cloud Monitoring Dashboard ($0/month)
# ------------------------------------------------------------------------------

resource "google_monitoring_dashboard" "awb_observability" {
  project = var.project_id
  dashboard_json = jsonencode({
    displayName = "${var.project_prefix} Observability & AI Telemetry ($0/mo)"
    mosaicLayout = {
      columns = 12
      tiles = [
        {
          xPos   = 0
          yPos   = 0
          width  = 6
          height = 4
          widget = {
            title = "AI Actions & Downloads (Log-based)"
            xyChart = {
              dataSets = [
                {
                  timeSeriesQuery = {
                    timeSeriesFilter = {
                      filter = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.ai_actions_count.name}\" resource.type=\"cloud_run_revision\""
                      aggregation = {
                        alignmentPeriod  = "60s"
                        perSeriesAligner = "ALIGN_RATE"
                      }
                    }
                  }
                  plotType = "LINE"
                },
                {
                  timeSeriesQuery = {
                    timeSeriesFilter = {
                      filter = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.downloads_count.name}\" resource.type=\"cloud_run_revision\""
                      aggregation = {
                        alignmentPeriod  = "60s"
                        perSeriesAligner = "ALIGN_RATE"
                      }
                    }
                  }
                  plotType = "LINE"
                }
              ]
            }
          }
        },
        {
          xPos   = 6
          yPos   = 0
          width  = 6
          height = 4
          widget = {
            title = "Security Signals: HTTP 5xx, 429 & Guardrails"
            xyChart = {
              dataSets = [
                {
                  timeSeriesQuery = {
                    timeSeriesFilter = {
                      filter = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.backend_http_500.name}\" resource.type=\"cloud_run_revision\""
                      aggregation = {
                        alignmentPeriod  = "60s"
                        perSeriesAligner = "ALIGN_RATE"
                      }
                    }
                  }
                  plotType = "LINE"
                },
                {
                  timeSeriesQuery = {
                    timeSeriesFilter = {
                      filter = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.rate_limit_429_count.name}\" resource.type=\"cloud_run_revision\""
                      aggregation = {
                        alignmentPeriod  = "60s"
                        perSeriesAligner = "ALIGN_RATE"
                      }
                    }
                  }
                  plotType = "LINE"
                },
                {
                  timeSeriesQuery = {
                    timeSeriesFilter = {
                      filter = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.guardrail_blocks_count.name}\" resource.type=\"cloud_run_revision\""
                      aggregation = {
                        alignmentPeriod  = "60s"
                        perSeriesAligner = "ALIGN_RATE"
                      }
                    }
                  }
                  plotType = "LINE"
                }
              ]
            }
          }
        },
        {
          xPos   = 0
          yPos   = 4
          width  = 12
          height = 4
          widget = {
            title = "AI Action Latency p95 (ms)"
            xyChart = {
              dataSets = [
                {
                  timeSeriesQuery = {
                    timeSeriesFilter = {
                      filter = "metric.type=\"logging.googleapis.com/user/${google_logging_metric.ai_action_latency_ms.name}\" resource.type=\"cloud_run_revision\""
                      aggregation = {
                        alignmentPeriod  = "60s"
                        perSeriesAligner = "ALIGN_PERCENTILE_95"
                      }
                    }
                  }
                  plotType = "LINE"
                }
              ]
            }
          }
        }
      ]
    }
  })
}
