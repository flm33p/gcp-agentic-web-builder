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

variable "scheduler_sync_site_ids" {
  description = "Deprecated legacy list kept for backwards compatibility; single sync_dispatcher job handles all due sites."
  type        = list(string)
  default     = []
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

variable "telegram_webhook_url" {
  type      = string
  sensitive = true
}
