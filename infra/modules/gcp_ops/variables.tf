variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "project_prefix" {
  type = string
}

variable "labels" {
  type = map(string)
}

variable "backend_service_name" {
  type = string
}

variable "backend_url" {
  type = string
}

variable "scheduler_sa_email" {
  type = string
}

variable "scheduler_cron" {
  type = string
}

variable "enable_billing_budget" {
  type = bool
}

variable "billing_account_id" {
  type = string
}

variable "monthly_budget_amount_usd" {
  type = number
}

variable "alert_5xx_threshold" {
  description = "Number of backend HTTP 5xx errors in alignment window required to trigger alert."
  type        = number
  default     = 3
}

variable "alert_5xx_duration" {
  description = "Sustained duration required before firing backend 5xx alert."
  type        = string
  default     = "300s"
}

variable "alert_429_threshold" {
  description = "Number of backend HTTP 429 responses in alignment window required to trigger alert."
  type        = number
  default     = 20
}

variable "alert_429_duration" {
  description = "Sustained duration required before firing backend 429 rate-limit alert."
  type        = string
  default     = "300s"
}

variable "alert_ai_latency_ms" {
  description = "p95 AI action latency threshold in milliseconds before firing alert (calibrated for generative RAG and LaTeX CV synthesis)."
  type        = number
  default     = 40000
}

variable "alert_ai_latency_duration" {
  description = "Sustained duration required before firing AI latency alert."
  type        = string
  default     = "300s"
}

variable "media_bucket_name" {
  description = "GCS bucket name used to store zipped Cloud Function source code when cloud_functions_alerts = true."
  type        = string
  default     = ""
}

variable "web_engine_uptime_host" {
  description = "Public hostname monitored by Cloud Monitoring synthetic Uptime Check."
  type        = string
  default     = ""
}

variable "web_engine_uptime_path" {
  description = "HTTP path probed by Cloud Monitoring synthetic Uptime Check."
  type        = string
  default     = "/healthz"
}

variable "enable_uptime_check" {
  description = "Enable Cloud Monitoring synthetic HTTPS Uptime Check against awb-web-engine."
  type        = bool
  default     = true
}

variable "cloud_functions_alerts" {
  description = "When true, deploy a decoupled Cloud Function v2 for Pub/Sub -> Telegram alerts instead of pushing to awb-backend."
  type        = bool
  default     = false
}
