# ==============================================================================
# Project Metadata & Deterministic Public URLs (avoids backend <-> web_engine cycle)
# ==============================================================================
data "google_project" "current" {
  project_id = var.project_id
}

locals {
  backend_deterministic_url = "https://${var.project_prefix}-backend-${data.google_project.current.number}.${var.region}.run.app"
  backend_oidc_audience_effective = join(",", compact([
    local.backend_deterministic_url,
    trimspace(var.backend_oidc_audience),
  ]))
  web_engine_public_url_effective = (
    trimspace(var.web_engine_public_url) != ""
    ? trimspace(var.web_engine_public_url)
    : "https://${var.project_prefix}-web-engine-${data.google_project.current.number}.${var.region}.run.app"
  )
}

# ==============================================================================
# Isolated VPC Network for Demo Admin Panel (Direct VPC Egress = $0/month)
# ==============================================================================
resource "google_compute_network" "demo_vpc" {
  project                 = var.project_id
  name                    = "${var.project_prefix}-demo-isolated-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "demo_subnet" {
  project                  = var.project_id
  name                     = "${var.project_prefix}-demo-isolated-subnet"
  ip_cidr_range            = "10.240.0.0/26"
  region                   = var.region
  network                  = google_compute_network.demo_vpc.id
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_15_MIN"
    flow_sampling        = 0.1
    metadata             = "EXCLUDE_ALL_METADATA"
  }
}

resource "google_compute_firewall" "demo_deny_egress" {
  project            = var.project_id
  name               = "${var.project_prefix}-demo-deny-egress"
  network            = google_compute_network.demo_vpc.name
  direction          = "EGRESS"
  priority           = 1000
  destination_ranges = ["0.0.0.0/0"]

  deny {
    protocol = "all"
  }

  log_config {
    metadata = "EXCLUDE_ALL_METADATA"
  }
}

# ==============================================================================
# 1. Backend API + FastMCP SSE (Cloud Run v2 — scales 0..2, 512Mi)
# ==============================================================================
resource "google_cloud_run_v2_service" "backend" {
  project             = var.project_id
  name                = "${var.project_prefix}-backend"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = true
  labels              = var.labels

  template {
    service_account                  = var.backend_sa_email
    max_instance_request_concurrency = 80
    timeout                          = "1800s"

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      image = var.backend_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      env {
        name  = "ENVIRONMENT"
        value = var.environment
      }
      env {
        name  = "LOG_LEVEL"
        value = "INFO"
      }
      env {
        name  = "GCP_PROJECT_ID"
        value = var.project_id
      }
      env {
        name  = "GCP_REGION"
        value = var.region
      }
      env {
        name  = "FIRESTORE_DATABASE"
        value = var.firestore_database_name
      }
      env {
        name  = "GCS_MEDIA_BUCKET"
        value = var.media_bucket_name
      }
      env {
        name  = "GCS_SIGNING_SERVICE_ACCOUNT_EMAIL"
        value = var.backend_sa_email
      }
      env {
        name  = "GCP_USE_METADATA_AUTH"
        value = "true"
      }
      env {
        name  = "USE_VERTEX_AI"
        value = tostring(var.use_vertex_ai)
      }
      env {
        name  = "SCHEDULER_SERVICE_ACCOUNT_EMAIL"
        value = var.scheduler_sa_email
      }
      env {
        name  = "PUBSUB_PUSH_SERVICE_ACCOUNT_EMAIL"
        value = var.scheduler_sa_email
      }
      env {
        name  = "REQUIRE_OIDC_AUTH"
        value = "true"
      }
      env {
        name  = "BACKEND_OIDC_AUDIENCE"
        value = local.backend_oidc_audience_effective
      }
      env {
        name  = "ALLOWED_CORS_ORIGINS"
        value = ""
      }
      env {
        name  = "ORIGIN_VERIFY_SECRET"
        value = var.origin_verify_secret
      }
      env {
        name  = "ADMIN_PANEL_SERVICE_ACCOUNT_EMAIL"
        value = var.admin_panel_sa_email
      }
      env {
        name  = "MCP_CLIENT_SERVICE_ACCOUNT_EMAIL"
        value = var.mcp_client_sa_email
      }
      env {
        name  = "WEB_ENGINE_SERVICE_ACCOUNT_EMAIL"
        value = var.web_engine_sa_email
      }
      env {
        name  = "ADMIN_ALLOWED_EMAILS"
        value = join(",", var.admin_allowed_emails)
      }
      env {
        name  = "GOOGLE_OAUTH_CLIENT_ID"
        value = var.google_oauth_client_id
      }
      env {
        name  = "PUBLIC_BASE_DOMAIN"
        value = var.public_base_domain
      }
      env {
        name  = "WEB_ENGINE_PUBLIC_URL"
        value = local.web_engine_public_url_effective
      }

      dynamic "env" {
        for_each = var.enable_secret_env_injection ? [1] : []
        content {
          name = "SECRET_VAULT_KEY"
          value_source {
            secret_key_ref {
              secret  = var.secret_vault_key_secret_id
              version = "latest"
            }
          }
        }
      }

      startup_probe {
        http_get {
          path = "/health"
          port = 8080
        }
        initial_delay_seconds = 2
        timeout_seconds       = 3
        period_seconds        = 5
        failure_threshold     = 5
      }

      liveness_probe {
        http_get {
          path = "/health"
          port = 8080
        }
        timeout_seconds   = 3
        period_seconds    = 30
        failure_threshold = 3
      }
    }
  }

  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
      scaling,
    ]
  }
}

# ==============================================================================
# 2. Public Astro + React Multisite Web Engine (scales 0..3, 512Mi)
# ==============================================================================
resource "google_cloud_run_v2_service" "web_engine" {
  project             = var.project_id
  name                = "${var.project_prefix}-web-engine"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = true
  labels              = var.labels

  template {
    service_account                  = var.web_engine_sa_email
    max_instance_request_concurrency = 80
    timeout                          = "120s"

    scaling {
      min_instance_count = 0
      max_instance_count = 3
    }

    containers {
      image = var.web_engine_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle          = true
        startup_cpu_boost = true
      }

      env {
        name  = "NODE_ENV"
        value = "production"
      }
      env {
        name  = "HOST"
        value = "0.0.0.0"
      }
      env {
        name  = "BACKEND_API_URL"
        value = local.backend_deterministic_url
      }
      env {
        name  = "PUBLIC_API_BASE_URL"
        value = ""
      }
      env {
        name  = "GCP_USE_METADATA_AUTH"
        value = "true"
      }
      env {
        name  = "PUBLIC_BASE_DOMAIN"
        value = var.public_base_domain
      }
      env {
        name  = "ORIGIN_VERIFY_SECRET"
        value = var.origin_verify_secret
      }

      startup_probe {
        tcp_socket {
          port = 8080
        }
        initial_delay_seconds = 2
        timeout_seconds       = 3
        period_seconds        = 5
        failure_threshold     = 5
      }

      liveness_probe {
        http_get {
          path = "/healthz"
          port = 8080
        }
        timeout_seconds   = 3
        period_seconds    = 30
        failure_threshold = 3
      }
    }
  }

  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
      scaling,
    ]
  }

  depends_on = [google_cloud_run_v2_service.backend]
}

# ==============================================================================
# 3. Private Admin Panel SPA + OIDC Proxy (URL #1 — Protected by Google ID Token + IAM)
# ==============================================================================
resource "google_cloud_run_v2_service" "admin_panel" {
  project             = var.project_id
  name                = "${var.project_prefix}-admin-panel"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = true
  labels              = merge(var.labels, { panel_mode = "private" })

  template {
    service_account                  = var.admin_panel_sa_email
    max_instance_request_concurrency = 80
    timeout                          = "1800s"

    scaling {
      min_instance_count = 0
      max_instance_count = 1
    }

    containers {
      image = var.admin_panel_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "256Mi"
        }
        cpu_idle = true
      }

      env {
        name  = "PANEL_MODE"
        value = "private"
      }
      env {
        name  = "BACKEND_API_URL"
        value = local.backend_deterministic_url
      }
      env {
        name  = "GCP_USE_METADATA_AUTH"
        value = "true"
      }
      env {
        name  = "ADMIN_ALLOWED_EMAILS"
        value = join(",", var.admin_allowed_emails)
      }
      env {
        name  = "GOOGLE_OAUTH_CLIENT_ID"
        value = var.google_oauth_client_id
      }
      env {
        name  = "CF_ACCESS_AUD"
        value = var.cf_access_aud
      }
      env {
        name  = "CF_ACCESS_TEAM_DOMAIN"
        value = var.cf_access_team_domain
      }

      startup_probe {
        http_get {
          path = "/healthz"
          port = 8080
        }
        timeout_seconds   = 3
        period_seconds    = 5
        failure_threshold = 4
      }
    }
  }

  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
      scaling,
    ]
  }

  depends_on = [google_cloud_run_v2_service.backend]
}

# ==============================================================================
# 4. Isolated Demo Admin Panel SPA (URL #2 — Zero Secrets + Isolated VPC)
# ==============================================================================
resource "google_cloud_run_v2_service" "demo_admin_panel" {
  project             = var.project_id
  name                = "${var.project_prefix}-demo-admin-panel"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = true
  labels              = merge(var.labels, { panel_mode = "demo_isolated" })

  template {
    service_account                  = var.demo_panel_sa_email
    max_instance_request_concurrency = 40
    timeout                          = "15s"

    scaling {
      min_instance_count = 0
      max_instance_count = 1
    }

    vpc_access {
      network_interfaces {
        network    = google_compute_network.demo_vpc.name
        subnetwork = google_compute_subnetwork.demo_subnet.name
      }
      egress = "ALL_TRAFFIC"
    }

    containers {
      image = var.demo_panel_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "256Mi"
        }
        cpu_idle = true
      }

      env {
        name  = "PANEL_MODE"
        value = "demo_isolated"
      }

      startup_probe {
        http_get {
          path = "/healthz"
          port = 8080
        }
        timeout_seconds   = 3
        period_seconds    = 5
        failure_threshold = 4
      }
    }
  }

  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
      scaling,
    ]
  }
}

# ==============================================================================
# Invoker Bindings (Public Static/SSR Frontends + Closed IAM Backend Invokers)
# ==============================================================================
resource "google_cloud_run_v2_service_iam_member" "public_invoker" {
  for_each = {
    web_engine       = google_cloud_run_v2_service.web_engine.name
    admin_panel      = google_cloud_run_v2_service.admin_panel.name
    demo_admin_panel = google_cloud_run_v2_service.demo_admin_panel.name
  }
  project  = var.project_id
  location = var.region
  name     = each.value
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "web_engine_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${var.web_engine_sa_email}"
}

resource "google_cloud_run_v2_service_iam_member" "admin_panel_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${var.admin_panel_sa_email}"
}

resource "google_cloud_run_v2_service_iam_member" "scheduler_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${var.scheduler_sa_email}"
}

resource "google_cloud_run_v2_service_iam_member" "mcp_client_invoker" {
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${var.mcp_client_sa_email}"
}

resource "google_cloud_run_v2_service_iam_member" "mcp_admin_invokers" {
  for_each = toset(distinct(concat(
    var.mcp_invoker_members,
    [for email in var.admin_allowed_emails : "user:${email}" if trimspace(email) != ""]
  )))
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.backend.name
  role     = "roles/run.invoker"
  member   = each.value
}
