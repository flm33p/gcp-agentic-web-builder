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

# Reads CLOUDFLARE_API_TOKEN from environment variables when enable_cloudflare = true.
# When enable_cloudflare = false, Cloudflare provider v4 still validates a 40-char token shape
# even though module.cloudflare_edge has count = 0 and makes zero API calls.
provider "cloudflare" {
  api_token = var.enable_cloudflare ? null : join("", [for i in range(40) : "0"])
}
