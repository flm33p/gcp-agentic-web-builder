variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "project_prefix" {
  type = string
}

variable "environment" {
  type = string
}

variable "labels" {
  type = map(string)
}

variable "use_vertex_ai" {
  type = bool
}

variable "enable_secret_env_injection" {
  type = bool
}

variable "media_bucket_name" {
  type = string
}

variable "firestore_database_name" {
  type = string
}

variable "secret_vault_key_secret_id" {
  type = string
}

variable "admin_allowed_emails" {
  type    = list(string)
  default = []
}

variable "google_oauth_client_id" {
  type    = string
  default = ""
}

variable "backend_oidc_audience" {
  type    = string
  default = ""
}

variable "cf_access_aud" {
  type    = string
  default = ""
}

variable "cf_access_team_domain" {
  type    = string
  default = ""
}

variable "origin_verify_secret" {
  type      = string
  default   = ""
  sensitive = true
}

variable "mcp_invoker_members" {
  type    = list(string)
  default = []
}

variable "backend_sa_email" {
  type = string
}

variable "web_engine_sa_email" {
  type = string
}

variable "admin_panel_sa_email" {
  type = string
}

variable "demo_panel_sa_email" {
  type = string
}

variable "scheduler_sa_email" {
  type = string
}

variable "mcp_client_sa_email" {
  type = string
}

variable "backend_image" {
  type = string
}

variable "web_engine_image" {
  type = string
}

variable "admin_panel_image" {
  type = string
}

variable "demo_panel_image" {
  type = string
}

variable "public_base_domain" {
  type    = string
  default = ""
}

variable "web_engine_public_url" {
  type    = string
  default = ""
}
