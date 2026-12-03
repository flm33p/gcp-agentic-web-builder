variable "project_id" {
  description = "Google Cloud Project ID dedicated to AI Web & Portfolio Engine."
  type        = string
}

variable "region" {
  description = "Primary GCP region. Use us-central1 to stay inside Always Free limits (GCS 5 GB + Cloud Run)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east1", "us-west1"], var.region)
    error_message = "Use an Always Free US region (us-central1, us-east1, or us-west1) to preserve the $0/month GCS free tier."
  }
}

variable "environment" {
  description = "Deployment environment label (dev, staging, prod)."
  type        = string
  default     = "prod"
}

variable "project_prefix" {
  description = "Short resource prefix used across GCP and Cloudflare names."
  type        = string
  default     = "awb"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,12}$", var.project_prefix))
    error_message = "project_prefix must be 2-13 lowercase alphanumeric/hyphen characters starting with a letter."
  }
}

variable "impersonate_service_account" {
  description = "Optional Service Account email to impersonate keyless (e.g. terraform-deployer@PROJECT_ID.iam.gserviceaccount.com)."
  type        = string
  default     = ""
}

variable "github_repository" {
  description = "GitHub repository in 'owner/repo' format allowed to authenticate via OIDC Workload Identity Federation."
  type        = string
  default     = "flm33p/gcp-agentic-web-builder"
}

variable "use_vertex_ai" {
  description = "Toggle between AI Studio Free Tier (false, $0/month perpetual) and Vertex AI IAM (true)."
  type        = bool
  default     = false
}

variable "enable_secret_env_injection" {
  description = "Attach Secret Manager version (secret-vault-key) to the backend Cloud Run service."
  type        = bool
  default     = true
}

variable "google_oauth_client_id" {
  description = "Google Identity Services OAuth 2.0 Client ID used by studio. Admin Panel to mint Google ID Tokens."
  type        = string
  default     = ""
}

variable "backend_oidc_audience" {
  description = "Optional extra OIDC audience URL(s) (CSV) accepted by awb-backend in addition to its deterministic Cloud Run v2 URL."
  type        = string
  default     = ""
}

variable "cf_access_aud" {
  description = "Optional Cloudflare Zero Trust Access Application AUD tag verified by studio. Admin Panel proxy."
  type        = string
  default     = ""
}

variable "cf_access_team_domain" {
  description = "Optional Cloudflare Zero Trust team domain (e.g. myteam.cloudflareaccess.com) for Access JWT verification."
  type        = string
  default     = ""
}

variable "origin_verify_secret" {
  description = "Optional shared secret sent by Cloudflare Worker (X-AWB-Origin-Verify) to trust CF-Connecting-IP."
  type        = string
  default     = ""
  sensitive   = true
}

variable "mcp_invoker_members" {
  description = "Additional IAM members (e.g. user:..., serviceAccount:...) granted roles/run.invoker on awb-backend for MCP access."
  type        = list(string)
  default     = []
}

variable "backend_image" {
  description = "Container image URI for FastAPI + FastMCP backend (use Artifact Registry URI once pushed by CI/CD)."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "web_engine_image" {
  description = "Container image URI for Astro + React multisite public web engine."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "admin_panel_image" {
  description = "Container image URI for the Private Admin Flutter Web SPA."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "demo_panel_image" {
  description = "Container image URI for the Isolated Demo Admin Flutter Web SPA."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "allowed_cors_origins" {
  description = "Allowed origins for direct PUT Signed URL uploads to the GCS media bucket."
  type        = list(string)
  default     = ["http://localhost:8080", "http://127.0.0.1:8080"]
}

variable "firestore_vector_dimension" {
  description = "Vector embedding dimension indexed in Firestore Vector Search (768 or 3072 for gemini-embedding-001)."
  type        = number
  default     = 768
}

variable "scheduler_sync_site_ids" {
  description = "Deprecated legacy list kept for backwards .tfvars compatibility; single sync_dispatcher job polls all due sites dynamically."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.scheduler_sync_site_ids) <= 3
    error_message = "Keep <= 3 Cloud Scheduler jobs to remain inside the GCP Always Free tier."
  }
}

variable "scheduler_cron" {
  description = "Every-6h cron expression for the single $0/month sync_dispatcher job matching SyncInterval.EVERY_6H (< 3 Always Free Cloud Scheduler jobs/month)."
  type        = string
  default     = "0 */6 * * *"
}

variable "enable_billing_budget" {
  description = "Create a GCP Billing Budget alert in Terraform (leave false if billing is managed solely by the Owner break-glass account)."
  type        = bool
  default     = false
}

variable "billing_account_id" {
  description = "GCP Billing Account ID (XXXXXX-XXXXXX-XXXXXX) used only when enable_billing_budget = true."
  type        = string
  default     = ""
}

variable "monthly_budget_amount_usd" {
  description = "Monthly budget cap in USD for GCP billing notifications."
  type        = number
  default     = 2
}

variable "telegram_webhook_url" {
  description = "Deprecated legacy webhook URL (alerts now route via Pub/Sub OIDC Push to /api/v1/admin/ops/monitoring-alert)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "alert_5xx_threshold" {
  description = "Backend HTTP 5xx count threshold within 60s alignment before firing Cloud Monitoring alert."
  type        = number
  default     = 3
}

variable "alert_5xx_duration" {
  description = "Sustained duration before firing backend 5xx Cloud Monitoring alert."
  type        = string
  default     = "300s"
}

variable "enable_cloudflare" {
  description = "Enable Cloudflare DNS, Pages mirror, $0/month Worker Load Balancer, and Zero Trust Access."
  type        = bool
  default     = false
}

variable "cloudflare_account_id" {
  description = "Cloudflare Account ID."
  type        = string
  default     = ""
}

variable "cloudflare_zone_id" {
  description = "Cloudflare DNS Zone ID for your custom domain."
  type        = string
  default     = ""
}

variable "cloudflare_domain" {
  description = "Root domain managed in Cloudflare (e.g. example.com)."
  type        = string
  default     = ""
}

variable "cloudflare_admin_allowed_emails" {
  description = "Email list authorized by Cloudflare Zero Trust Access to reach the private Admin Panel."
  type        = list(string)
  default     = []
}

variable "portfolio_gcp_weight" {
  description = "Deprecated legacy weight (root domain now routes directly to Cloud Run web_engine)."
  type        = number
  default     = 100

  validation {
    condition     = var.portfolio_gcp_weight >= 0 && var.portfolio_gcp_weight <= 100
    error_message = "portfolio_gcp_weight must be between 0 and 100."
  }
}

variable "web_engine_public_url" {
  description = "Optional override for awb-web-engine public HTTPS URL injected into backend (defaults to deterministic Cloud Run v2 URL)."
  type        = string
  default     = ""
}
