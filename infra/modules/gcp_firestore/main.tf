resource "google_firestore_database" "default" {
  project                           = var.project_id
  name                              = "(default)"
  location_id                       = var.region
  type                              = "FIRESTORE_NATIVE"
  concurrency_mode                  = "OPTIMISTIC"
  app_engine_integration_mode       = "DISABLED"
  point_in_time_recovery_enablement = "POINT_IN_TIME_RECOVERY_DISABLED"
  delete_protection_state           = "DELETE_PROTECTION_ENABLED"
}

resource "google_firestore_field" "ttl_expire_at" {
  for_each   = toset(["_admin_runs", "_admin_vault", "_admin_connections", "_admin_passkey_challenges", "_telemetry_events", "_telemetry_daily"])
  project    = var.project_id
  database   = google_firestore_database.default.name
  collection = each.value
  field      = "expire_at"

  ttl_config {}
}

resource "google_firestore_index" "rag_chunks_vector_index" {
  project     = var.project_id
  database    = google_firestore_database.default.name
  collection  = "rag_chunks"
  query_scope = "COLLECTION_GROUP"

  fields {
    field_path = "site_id"
    order      = "ASCENDING"
  }

  fields {
    field_path = "section_id"
    order      = "ASCENDING"
  }

  fields {
    field_path = "__name__"
    order      = "ASCENDING"
  }

  fields {
    field_path = "embedding"
    vector_config {
      dimension = var.firestore_vector_dimension
      flat {}
    }
  }
}

resource "google_firestore_index" "rag_chunks_site_vector_index" {
  project     = var.project_id
  database    = google_firestore_database.default.name
  collection  = "rag_chunks"
  query_scope = "COLLECTION_GROUP"

  fields {
    field_path = "site_id"
    order      = "ASCENDING"
  }

  fields {
    field_path = "__name__"
    order      = "ASCENDING"
  }

  fields {
    field_path = "embedding"
    vector_config {
      dimension = var.firestore_vector_dimension
      flat {}
    }
  }
}
