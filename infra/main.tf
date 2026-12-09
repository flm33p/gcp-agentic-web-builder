locals {
  common_labels = {
    project     = "ai-web-portfolio-engine"
    environment = var.environment
    managed_by  = "terraform"
    cost_tier   = "free-tier"
  }

  required_gcp_apis = toset([
    "artifactregistry.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "cloudscheduler.googleapis.com",
    "compute.googleapis.com",
    "firestore.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
    "pubsub.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "storage.googleapis.com",
    "translate.googleapis.com",
  ])

  optional_vertex_api           = var.use_vertex_ai ? toset(["aiplatform.googleapis.com"]) : toset([])
  optional_budget_api           = var.enable_billing_budget ? toset(["billingbudgets.googleapis.com"]) : toset([])
  optional_cloud_functions_apis = var.cloud_functions_alerts ? toset(["cloudfunctions.googleapis.com", "eventarc.googleapis.com"]) : toset([])
  all_gcp_apis                  = setunion(local.required_gcp_apis, local.optional_vertex_api, local.optional_budget_api, local.optional_cloud_functions_apis)

  web_engine_uptime_host = (
    var.enable_cloudflare && trimspace(var.cloudflare_domain) != ""
    ? trimspace(var.cloudflare_domain)
    : replace(module.gcp_cloud_run.web_engine_url, "https://", "")
  )

  cors_origins_effective = distinct(concat(
    var.allowed_cors_origins,
    var.enable_cloudflare && var.cloudflare_domain != "" ? [
      "https://${var.cloudflare_domain}",
      "https://www.${var.cloudflare_domain}",
      "https://studio.${var.cloudflare_domain}",
      "https://builder.${var.cloudflare_domain}",
    ] : []
  ))
}

resource "google_project_service" "enabled" {
  for_each           = local.all_gcp_apis
  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

module "gcp_iam_oidc" {
  source = "./modules/gcp_iam_oidc"

  project_id              = var.project_id
  project_prefix          = var.project_prefix
  github_repository       = var.github_repository
  use_vertex_ai           = var.use_vertex_ai
  mcp_impersonator_emails = var.cloudflare_admin_allowed_emails

  depends_on = [google_project_service.enabled]
}

module "gcp_storage" {
  source = "./modules/gcp_storage"

  project_id           = var.project_id
  region               = var.region
  project_prefix       = var.project_prefix
  environment          = var.environment
  labels               = local.common_labels
  allowed_cors_origins = local.cors_origins_effective
  backend_sa_email     = module.gcp_iam_oidc.backend_sa_email

  depends_on = [google_project_service.enabled]
}

module "gcp_firestore" {
  source = "./modules/gcp_firestore"

  project_id                 = var.project_id
  region                     = var.region
  firestore_vector_dimension = var.firestore_vector_dimension

  depends_on = [google_project_service.enabled]
}

module "gcp_secrets_registry" {
  source = "./modules/gcp_secrets_registry"

  project_id       = var.project_id
  region           = var.region
  project_prefix   = var.project_prefix
  labels           = local.common_labels
  backend_sa_email = module.gcp_iam_oidc.backend_sa_email
  github_sa_email  = module.gcp_iam_oidc.github_cd_sa_email

  depends_on = [google_project_service.enabled]
}

module "gcp_cloud_run" {
  source = "./modules/gcp_cloud_run"

  project_id                  = var.project_id
  region                      = var.region
  project_prefix              = var.project_prefix
  environment                 = var.environment
  labels                      = local.common_labels
  use_vertex_ai               = var.use_vertex_ai
  enable_secret_env_injection = var.enable_secret_env_injection
  media_bucket_name           = module.gcp_storage.media_bucket_name
  firestore_database_name     = module.gcp_firestore.database_name
  secret_vault_key_secret_id  = module.gcp_secrets_registry.secret_vault_key_secret_id
  backend_sa_email            = module.gcp_iam_oidc.backend_sa_email
  web_engine_sa_email         = module.gcp_iam_oidc.web_engine_sa_email
  admin_panel_sa_email        = module.gcp_iam_oidc.admin_panel_sa_email
  demo_panel_sa_email         = module.gcp_iam_oidc.demo_panel_sa_email
  scheduler_sa_email          = module.gcp_iam_oidc.scheduler_sa_email
  mcp_client_sa_email         = module.gcp_iam_oidc.mcp_client_sa_email
  backend_image               = var.backend_image
  web_engine_image            = var.web_engine_image
  admin_panel_image           = var.admin_panel_image
  demo_panel_image            = var.demo_panel_image
  public_base_domain          = var.enable_cloudflare ? var.cloudflare_domain : ""
  web_engine_public_url       = var.web_engine_public_url
  admin_allowed_emails        = var.cloudflare_admin_allowed_emails
  google_oauth_client_id      = var.google_oauth_client_id
  backend_oidc_audience       = var.backend_oidc_audience
  cf_access_aud               = var.cf_access_aud
  cf_access_team_domain       = var.cf_access_team_domain
  origin_verify_secret        = var.origin_verify_secret
  mcp_invoker_members         = var.mcp_invoker_members

  depends_on = [
    module.gcp_iam_oidc,
    module.gcp_storage,
    module.gcp_firestore,
    module.gcp_secrets_registry,
  ]
}

module "gcp_ops" {
  source = "./modules/gcp_ops"

  project_id                = var.project_id
  region                    = var.region
  project_prefix            = var.project_prefix
  labels                    = local.common_labels
  backend_service_name      = module.gcp_cloud_run.backend_service_name
  backend_url               = module.gcp_cloud_run.backend_deterministic_url
  scheduler_sa_email        = module.gcp_iam_oidc.scheduler_sa_email
  scheduler_cron            = var.scheduler_cron
  enable_billing_budget     = var.enable_billing_budget
  billing_account_id        = var.billing_account_id
  monthly_budget_amount_usd = var.monthly_budget_amount_usd
  alert_5xx_threshold       = var.alert_5xx_threshold
  alert_5xx_duration        = var.alert_5xx_duration
  media_bucket_name         = module.gcp_storage.media_bucket_name
  web_engine_uptime_host    = local.web_engine_uptime_host
  enable_uptime_check       = var.enable_uptime_check
  cloud_functions_alerts    = var.cloud_functions_alerts

  depends_on = [module.gcp_cloud_run]
}

module "cloudflare_edge" {
  count  = var.enable_cloudflare ? 1 : 0
  source = "./modules/cloudflare_edge"

  project_prefix        = var.project_prefix
  cloudflare_account_id = var.cloudflare_account_id
  cloudflare_zone_id    = var.cloudflare_zone_id
  cloudflare_domain     = var.cloudflare_domain
  backend_url           = module.gcp_cloud_run.backend_url
  web_engine_url        = module.gcp_cloud_run.web_engine_url
  admin_panel_url       = module.gcp_cloud_run.admin_panel_url
  demo_panel_url        = module.gcp_cloud_run.demo_panel_url
  admin_allowed_emails  = var.cloudflare_admin_allowed_emails
  origin_verify_secret  = var.origin_verify_secret
}
