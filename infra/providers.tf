provider "google" {
  project                     = var.project_id
  region                      = var.region
  impersonate_service_account = var.impersonate_service_account != "" ? var.impersonate_service_account : null
}

provider "google-beta" {
  project                     = var.project_id
  region                      = var.region
  impersonate_service_account = var.impersonate_service_account != "" ? var.impersonate_service_account : null
}

# Reads CLOUDFLARE_API_TOKEN from environment variables (never store tokens in .tfvars).
provider "cloudflare" {}
