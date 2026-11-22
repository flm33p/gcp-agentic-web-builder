resource "google_artifact_registry_repository" "containers" {
  project                = var.project_id
  location               = var.region
  repository_id          = "${var.project_prefix}-containers"
  description            = "Docker images for backend, web_engine, admin_panel, and demo_admin_panel."
  format                 = "DOCKER"
  labels                 = var.labels
  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "delete-untagged-after-7d"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "604800s"
    }
  }

  cleanup_policies {
    id     = "keep-3-most-recent"
    action = "KEEP"
    most_recent_versions {
      keep_count = 3
    }
  }
}

resource "google_artifact_registry_repository_iam_member" "github_cd_writer" {
  project    = var.project_id
  location   = google_artifact_registry_repository.containers.location
  repository = google_artifact_registry_repository.containers.name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${var.github_sa_email}"
}

resource "google_secret_manager_secret" "mcp_admin_token" {
  project   = var.project_id
  secret_id = "${var.project_prefix}-mcp-admin-token"
  labels    = var.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret" "secret_vault_key" {
  project   = var.project_id
  secret_id = "${var.project_prefix}-secret-vault-key"
  labels    = var.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_iam_member" "backend_mcp_token_accessor" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.mcp_admin_token.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${var.backend_sa_email}"
}

resource "google_secret_manager_secret_iam_member" "backend_vault_key_accessor" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.secret_vault_key.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${var.backend_sa_email}"
}
