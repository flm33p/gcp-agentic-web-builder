variable "project_prefix" {
  type = string
}

variable "cloudflare_account_id" {
  type = string
}

variable "cloudflare_zone_id" {
  type = string
}

variable "cloudflare_domain" {
  type = string
}

variable "backend_url" {
  type = string
}

variable "web_engine_url" {
  type = string
}

variable "admin_panel_url" {
  type = string
}

variable "demo_panel_url" {
  type = string
}

variable "admin_allowed_emails" {
  type = list(string)
}

variable "portfolio_gcp_weight" {
  type = number
}
