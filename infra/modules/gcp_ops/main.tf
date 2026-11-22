resource "google_pubsub_topic" "alerts" {
  project = var.project_id
  name    = "${var.project_prefix}-budget-and-ops-alerts"
  labels  = var.labels
}

resource "google_cloud_scheduler_job" "daily_site_sync" {
  for_each    = toset(var.scheduler_sync_site_ids)
  project     = var.project_id
  region      = var.region
  name        = "${var.project_prefix}-sync-${each.value}"
  description = "Daily $0/month ETag/SHA-256 delta sync for site '${each.value}'."
  schedule    = var.scheduler_cron
  time_zone   = "UTC"

  http_target {
    http_method = "POST"
    uri         = "${var.backend_url}/api/v1/admin/sites/${each.value}/sync"
    body        = base64encode(jsonencode({ force = false }))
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

resource "google_monitoring_notification_channel" "telegram_webhook" {
  count        = var.telegram_webhook_url != "" ? 1 : 0
  project      = var.project_id
  display_name = "Telegram Ops & Chaos Webhook"
  type         = "webhook_tokenauth"

  labels = {
    url = var.telegram_webhook_url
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
      duration        = "0s"
      comparison      = "COMPARISON_GT"
      threshold_value = 0

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_DELTA"
      }
    }
  }

  notification_channels = var.telegram_webhook_url != "" ? [google_monitoring_notification_channel.telegram_webhook[0].id] : []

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
    threshold_percent = 0.2
  }
  threshold_rules {
    threshold_percent = 0.5
  }
  threshold_rules {
    threshold_percent = 1.0
  }

  all_updates_rule {
    pubsub_topic                   = google_pubsub_topic.alerts.id
    disable_default_iam_recipients = false
  }
}
