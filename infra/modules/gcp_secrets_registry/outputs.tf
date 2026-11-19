output "repository_uri" {
  value = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.containers.repository_id}"
}

output "mcp_admin_token_secret_id" {
  value = google_secret_manager_secret.mcp_admin_token.secret_id
}

output "secret_vault_key_secret_id" {
  value = google_secret_manager_secret.secret_vault_key.secret_id
}
