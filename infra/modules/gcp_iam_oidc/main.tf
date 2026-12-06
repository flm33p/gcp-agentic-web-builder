resource "google_service_account" "backend" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-backend-sa"
  display_name = "Backend FastAPI + FastMCP Service Account"
  description  = "Least-privilege identity for Cloud Run backend (Firestore, GCS signBlob, Secret Manager)."
}

resource "google_service_account" "web_engine" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-web-engine-sa"
  display_name = "Astro Web Engine Service Account"
  description  = "Runtime identity for public Astro + React SSR service (read-only public API client)."
}

resource "google_service_account" "admin_panel" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-admin-panel-sa"
  display_name = "Private Admin Panel SPA Service Account"
  description  = "Zero-secret static Nginx identity for Private Admin Flutter Web SPA."
}

resource "google_service_account" "demo_panel" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-demo-panel-sa"
  display_name = "Isolated Demo Panel SPA Service Account"
  description  = "Zero-privilege, zero-secret identity for Demo Admin SPA inside isolated VPC."
}

resource "google_service_account" "scheduler" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-scheduler-sa"
  display_name = "Cloud Scheduler OIDC Invoker Service Account"
  description  = "Identity used by Cloud Scheduler daily cron to invoke /admin/sites/{id}/sync."
}

resource "google_service_account" "mcp_client" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-mcp-client-sa"
  display_name = "Dedicated Zero-Privilege MCP Client Service Account"
  description  = "Least-privilege identity impersonated by admins for Zero-Bearer MCP /mcp/ access (0 project roles)."
}

resource "google_service_account_iam_member" "mcp_client_impersonators" {
  for_each = toset([
    for email in var.mcp_impersonator_emails : "user:${trimspace(email)}"
    if trimspace(email) != ""
  ])
  service_account_id = google_service_account.mcp_client.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = each.value
}

resource "google_service_account" "github_cd" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-github-cd-sa"
  display_name = "GitHub Actions Keyless CD Service Account"
  description  = "Impersonated via Workload Identity Federation (OIDC) without static JSON keys."
}

# Backend least-privilege project roles (Firestore + Logging + Metrics)
resource "google_project_iam_member" "backend_roles" {
  for_each = toset([
    "roles/datastore.user",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/cloudtranslate.user",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.backend.email}"
}

resource "google_project_iam_member" "backend_vertex_ai" {
  count   = var.use_vertex_ai ? 1 : 0
  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = "serviceAccount:${google_service_account.backend.email}"
}

# Keyless V4 Signed URLs via IAM Credentials signBlob on itself (no private key file)
resource "google_service_account_iam_member" "backend_self_sign_blob" {
  service_account_id = google_service_account.backend.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:${google_service_account.backend.email}"
}

# GitHub CD least-privilege deployment permissions (Cloud Run Developer + actAs runtime SAs)
resource "google_project_iam_member" "github_cd_run_admin" {
  project = var.project_id
  role    = "roles/run.developer"
  member  = "serviceAccount:${google_service_account.github_cd.email}"
}

resource "google_service_account_iam_member" "github_cd_act_as_runtime" {
  for_each = {
    backend     = google_service_account.backend.name
    web_engine  = google_service_account.web_engine.name
    admin_panel = google_service_account.admin_panel.name
    demo_panel  = google_service_account.demo_panel.name
  }
  service_account_id = each.value
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${google_service_account.github_cd.email}"
}

# Workload Identity Federation (OIDC) for GitHub Actions — 0 static JSON keys
resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = "${var.project_prefix}-github-pool"
  display_name              = "GitHub Actions OIDC Pool"
  description               = "Federates GitHub Actions OIDC tokens for keyless Cloud Run deployment."
}

resource "google_iam_workload_identity_pool_provider" "github_oidc" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-oidc"
  display_name                       = "GitHub Actions OIDC Provider"
  attribute_condition                = "assertion.repository == '${var.github_repository}' && assertion.ref == 'refs/heads/main'"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.actor"      = "assertion.actor"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account_iam_member" "github_oidc_impersonation" {
  service_account_id = google_service_account.github_cd.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}

# Read-only Service Account for Grafana Cloud Free Tier (Monitoring + Logging Viewer)
resource "google_service_account" "grafana_reader" {
  project      = var.project_id
  account_id   = "${var.project_prefix}-grafana-ro-sa"
  display_name = "Grafana Cloud Read-Only Observability SA"
  description  = "Least-privilege read-only identity for Grafana Cloud Free Tier data sources (Monitoring + Logging)."
}

resource "google_project_iam_member" "grafana_reader_roles" {
  for_each = toset([
    "roles/monitoring.viewer",
    "roles/logging.viewer",
  ])
  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.grafana_reader.email}"
}
