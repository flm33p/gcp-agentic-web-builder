"""Static guardrail tests for Block 4A Terraform (/infra), Dockerfiles, and Hybrid Worker LB."""

from __future__ import annotations

from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
INFRA_DIR = REPO_ROOT / "infra"


def _strip_hcl_comments_and_strings(text: str) -> str:
    """Return text stripped of comments and double-quoted literals for brace balance checks."""
    out: list[str] = []
    i = 0
    in_string = False
    n = len(text)
    while i < n:
        ch = text[i]
        if not in_string and ch == "#":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if not in_string and text[i : i + 2] == "//":
            while i < n and text[i] != "\n":
                i += 1
            continue
        if not in_string and text[i : i + 2] == "/*":
            end = text.find("*/", i + 2)
            i = n if end == -1 else end + 2
            continue
        if ch == '"' and (i == 0 or text[i - 1] != "\\"):
            in_string = not in_string
            i += 1
            continue
        if not in_string:
            out.append(ch)
        i += 1
    return "".join(out)


def test_infra_modules_and_balanced_hcl_syntax() -> None:
    """Verify all Terraform root files and 7 modules exist with balanced braces and no secrets."""
    expected_root_files = [
        "versions.tf",
        "providers.tf",
        "variables.tf",
        "main.tf",
        "outputs.tf",
        "terraform.tfvars.example",
        "backend.hcl.example",
        "README.md",
    ]
    for name in expected_root_files:
        assert (INFRA_DIR / name).is_file(), f"Missing infra file: {name}"

    expected_modules = [
        "gcp_iam_oidc",
        "gcp_storage",
        "gcp_firestore",
        "gcp_secrets_registry",
        "gcp_cloud_run",
        "gcp_ops",
        "cloudflare_edge",
    ]
    for mod in expected_modules:
        mod_dir = INFRA_DIR / "modules" / mod
        for tf_name in ("main.tf", "variables.tf", "outputs.tf"):
            assert (mod_dir / tf_name).is_file(), f"Missing {mod}/{tf_name}"

    tf_files = list(INFRA_DIR.rglob("*.tf"))
    assert len(tf_files) >= 26

    forbidden_resources = [
        "google_sql_database_instance",
        "google_service_account_key",
        "google_vpc_access_connector",
        "google_compute_global_forwarding_rule",
    ]

    for tf_file in tf_files:
        content = tf_file.read_text(encoding="utf-8")
        cleaned = _strip_hcl_comments_and_strings(content)
        assert cleaned.count("{") == cleaned.count("}"), f"Unbalanced braces in {tf_file}"
        for forbidden in forbidden_resources:
            assert forbidden not in content, f"Forbidden resource '{forbidden}' found in {tf_file}"


def test_infra_free_tier_security_and_isolation_guardrails() -> None:
    """Verify $0/month scaling, keyless IAM/OIDC, VPC demo isolation, GCS hardening, and Lote 2 edge routing."""
    root_main_tf = (INFRA_DIR / "main.tf").read_text(encoding="utf-8")
    assert "https://studio.${var.cloudflare_domain}" in root_main_tf
    assert "https://builder.${var.cloudflare_domain}" in root_main_tf
    assert "https://admin." not in root_main_tf
    assert "https://demo-admin." not in root_main_tf
    assert "public_base_domain" in root_main_tf
    assert "web_engine_public_url" in root_main_tf

    cloud_run_tf = (INFRA_DIR / "modules" / "gcp_cloud_run" / "main.tf").read_text(encoding="utf-8")
    for svc in ('"backend"', '"web_engine"', '"admin_panel"', '"demo_admin_panel"'):
        assert f'resource "google_cloud_run_v2_service" {svc}' in cloud_run_tf
    assert cloud_run_tf.count("min_instance_count = 0") == 4
    assert cloud_run_tf.count("cpu_idle") >= 4
    assert cloud_run_tf.count("template[0].containers[0].image") == 4
    assert cloud_run_tf.replace("\r\n", "\n").count("client_version,\n      scaling,") == 4
    assert 'name  = "SCHEDULER_SERVICE_ACCOUNT_EMAIL"' in cloud_run_tf
    assert 'name  = "PUBSUB_PUSH_SERVICE_ACCOUNT_EMAIL"' in cloud_run_tf
    assert 'name  = "CLOUDFLARE_PAGES_PROJECT"' not in cloud_run_tf
    assert cloud_run_tf.count("deletion_protection = true") == 4
    assert 'name  = "GCP_USE_METADATA_AUTH"' in cloud_run_tf
    assert 'data "google_project" "current"' in cloud_run_tf
    assert 'name  = "PUBLIC_BASE_DOMAIN"' in cloud_run_tf
    assert 'name  = "WEB_ENGINE_PUBLIC_URL"' in cloud_run_tf
    assert "tcp_socket" in cloud_run_tf
    assert 'name  = "MCP_CLIENT_SERVICE_ACCOUNT_EMAIL"' in cloud_run_tf
    assert 'resource "google_cloud_run_v2_service_iam_member" "mcp_client_invoker"' in cloud_run_tf
    backend_section = cloud_run_tf.split('resource "google_cloud_run_v2_service" "backend"')[1].split(
        'resource "google_cloud_run_v2_service" "web_engine"'
    )[0]
    assert "google_cloud_run_v2_service.web_engine" not in backend_section
    assert "demo_vpc" in cloud_run_tf
    assert "demo_deny_egress" in cloud_run_tf
    assert "vpc_access" in cloud_run_tf
    assert 'timeout                          = "1800s"' in backend_section
    web_engine_section = cloud_run_tf.split('resource "google_cloud_run_v2_service" "web_engine"')[1].split(
        'resource "google_cloud_run_v2_service" "admin_panel"'
    )[0]
    assert "max_instance_count = 3" in web_engine_section
    assert "liveness_probe" in web_engine_section
    assert 'path = "/healthz"' in web_engine_section

    firestore_tf = (INFRA_DIR / "modules" / "gcp_firestore" / "main.tf").read_text(encoding="utf-8")
    assert 'field_path = "section_id"' in firestore_tf
    assert 'delete_protection_state           = "DELETE_PROTECTION_ENABLED"' in firestore_tf
    assert 'resource "google_firestore_field" "ttl_expire_at"' in firestore_tf
    assert 'field      = "expire_at"' in firestore_tf
    assert '"_telemetry_events"' in firestore_tf
    assert '"_telemetry_daily"' in firestore_tf

    ops_tf = (INFRA_DIR / "modules" / "gcp_ops" / "main.tf").read_text(encoding="utf-8")
    assert 'resource "google_cloud_scheduler_job" "sync_dispatcher"' in ops_tf
    assert "/api/v1/admin/sync/dispatch" in ops_tf
    assert 'resource "google_pubsub_subscription" "alerts_to_backend_telegram"' in ops_tf
    assert "/api/v1/admin/ops/monitoring-alert" in ops_tf
    assert 'type         = "pubsub"' in ops_tf
    assert "gcp-sa-monitoring-notification" in ops_tf
    assert "webhook_tokenauth" not in ops_tf
    for metric_res in (
        "ai_actions_count",
        "downloads_count",
        "guardrail_blocks_count",
        "rate_limit_429_count",
        "ai_action_latency_ms",
    ):
        assert f'resource "google_logging_metric" "{metric_res}"' in ops_tf
    assert 'resource "google_monitoring_alert_policy" "backend_429_alert"' in ops_tf
    assert 'resource "google_monitoring_alert_policy" "ai_latency_alert"' in ops_tf
    assert 'resource "google_monitoring_dashboard" "awb_observability"' in ops_tf
    assert 'resource "google_pubsub_topic" "alerts_dlq"' in ops_tf
    assert "dead_letter_policy" in ops_tf
    assert 'resource "google_monitoring_uptime_check_config" "web_engine_healthz"' in ops_tf
    assert 'resource "google_monitoring_alert_policy" "web_engine_uptime_alert"' in ops_tf
    assert 'resource "google_cloudfunctions2_function" "telegram_alerts"' in ops_tf
    assert "var.cloud_functions_alerts" in ops_tf

    storage_tf = (INFRA_DIR / "modules" / "gcp_storage" / "main.tf").read_text(encoding="utf-8")
    assert "uniform_bucket_level_access = true" in storage_tf
    assert 'public_access_prevention    = "enforced"' in storage_tf
    assert "lifecycle_rule" in storage_tf
    assert '"drafts/"' in storage_tf
    assert '"firestore-backups/"' in storage_tf
    assert "AbortIncompleteMultipartUpload" in storage_tf
    assert "roles/storage.objectUser" in storage_tf
    assert "roles/storage.objectAdmin" not in storage_tf

    secrets_reg_tf = (INFRA_DIR / "modules" / "gcp_secrets_registry" / "main.tf").read_text(encoding="utf-8")
    assert 'tag_state  = "ANY"' in secrets_reg_tf
    assert "keep_count = 2" in secrets_reg_tf

    root_vars_tf = (INFRA_DIR / "variables.tf").read_text(encoding="utf-8")
    assert 'default     = "0 */6 * * *"' in root_vars_tf
    assert "FORECASTED_SPEND" in ops_tf

    iam_tf = (INFRA_DIR / "modules" / "gcp_iam_oidc" / "main.tf").read_text(encoding="utf-8")
    assert 'resource "google_service_account" "mcp_client"' in iam_tf
    assert 'resource "google_service_account_iam_member" "mcp_client_impersonators"' in iam_tf
    assert "google_iam_workload_identity_pool" in iam_tf
    assert "https://token.actions.githubusercontent.com" in iam_tf
    assert "roles/iam.serviceAccountTokenCreator" in iam_tf
    assert "roles/run.developer" in iam_tf
    assert "roles/run.admin" not in iam_tf
    assert "refs/heads/main" in iam_tf
    assert "refs/heads/develop" not in iam_tf
    assert 'resource "google_service_account" "grafana_reader"' in iam_tf
    assert "roles/monitoring.viewer" in iam_tf
    assert "roles/logging.viewer" in iam_tf

    import json

    grafana_json = json.loads(
        (INFRA_DIR / "observability" / "grafana_dashboard.json").read_text(encoding="utf-8")
    )
    assert len(grafana_json["panels"]) >= 5
    deployment_doc = (REPO_ROOT / "docs" / "DEPLOYMENT.md").read_text(encoding="utf-8")
    assert "grafana_dashboard.json" in deployment_doc

    cf_tf = (INFRA_DIR / "modules" / "cloudflare_edge" / "main.tf").read_text(encoding="utf-8")
    assert "cloudflare_pages_project" not in cf_tf
    assert "cloudflare_workers_script" in cf_tf
    assert "cloudflare_zero_trust_access_application" in cf_tf
    assert 'content    = file("${path.module}/worker/hybrid_lb.js")' in cf_tf
    assert '"@"     = local.web_engine_host' in cf_tf
    assert "www     = local.web_engine_host" in cf_tf
    assert "studio  = local.admin_panel_host" in cf_tf
    assert "builder = local.demo_panel_host" in cf_tf
    assert '"*"     = local.web_engine_host' in cf_tf
    assert 'pattern     = "*.${var.cloudflare_domain}/*"' in cf_tf
    assert 'domain           = "studio.${var.cloudflare_domain}"' in cf_tf
    assert 'name = "PUBLIC_BASE_DOMAIN"' in cf_tf
    assert 'name = "ORIGIN_VERIFY_SECRET"' in cf_tf
    for legacy in (
        '"admin"',
        '"demo-admin"',
        '"repo"',
        '"comparador"',
        '"noticias"',
        "admin.${var.cloudflare_domain}",
        "demo-admin.${var.cloudflare_domain}",
        "CLOUDFLARE_PAGES_ORIGIN",
    ):
        assert legacy not in cf_tf

    cf_outputs = (INFRA_DIR / "modules" / "cloudflare_edge" / "outputs.tf").read_text(encoding="utf-8")
    assert "studio_admin_url" in cf_outputs
    assert "builder_demo_url" in cf_outputs
    assert "wildcard_sites_pattern" in cf_outputs
    assert "admin_access_aud" in cf_outputs

    worker_js = (INFRA_DIR / "modules" / "cloudflare_edge" / "worker" / "hybrid_lb.js").read_text(
        encoding="utf-8"
    )
    assert "X-Served-By" in worker_js
    assert "X-Failover-Triggered" in worker_js
    assert "X-AWB-Edge-Cache" in worker_js
    assert "STALE_CACHE_MAX_AGE_SECONDS" in worker_js
    assert "buildStaleCacheKey" in worker_js
    assert "tryServeStaleFallback" in worker_js
    assert '"STALE"' in worker_js
    assert "caches.default" in worker_js
    assert "GCP_ORIGIN" in worker_js
    assert "ORIGIN_VERIFY_SECRET" in worker_js
    assert "X-AWB-Origin-Verify" in worker_js
    assert "PUBLIC_BASE_DOMAIN" in worker_js
    assert 'subLabel === "studio"' in worker_js
    assert 'subLabel === "builder"' in worker_js
    assert '"wildcard-subdomain"' in worker_js
    assert '"direct-root-origin"' in worker_js
    for legacy_site in ("repo-landing", "laptop-comparator", "ai-news", "defaultSiteId"):
        assert legacy_site not in worker_js
    # Error JSON returned to visitors must not leak upstream detail strings
    error_resp_section = worker_js.split("buildErrorResponse")[1].split("proxyDirect")[0]
    assert "JSON.stringify" in error_resp_section
    assert "detail:" not in error_resp_section.split("JSON.stringify")[1]


def test_dockerfiles_non_root_and_cloud_run_port_8080() -> None:
    """Verify web_engine and admin_panel Dockerfiles follow non-root Cloud Run conventions."""
    web_df = (REPO_ROOT / "web_engine" / "Dockerfile").read_text(encoding="utf-8")
    assert "USER node" in web_df
    assert "EXPOSE 8080" in web_df
    assert "HEALTHCHECK" in web_df
    assert "/healthz" in web_df
    assert "./dist/server/entry.mjs" in web_df

    admin_df = (REPO_ROOT / "admin_panel" / "Dockerfile").read_text(encoding="utf-8")
    assert "USER node" in admin_df
    assert "EXPOSE 8080" in admin_df
    assert "--no-web-resources-cdn" in admin_df
    assert "PANEL_MODE" not in admin_df
    assert "HEALTHCHECK" in admin_df
    assert "/app/proxy/server.mjs" in admin_df
    assert "nginx" not in admin_df.lower()
    assert not (REPO_ROOT / "admin_panel" / "nginx.conf").exists()
    assert (REPO_ROOT / "scripts" / "backup_firestore_to_gcs.ps1").is_file()
    assert (REPO_ROOT / "scripts" / "backup_firestore_to_gcs.sh").is_file()

    proxy_mjs = (REPO_ROOT / "admin_panel" / "proxy" / "server.mjs").read_text(encoding="utf-8")
    assert "/healthz" in proxy_mjs
    assert "x-admin-id-token" in proxy_mjs.lower()
    assert "BACKEND_API_URL" in proxy_mjs


def test_telegram_alerts_cloud_function_formatter() -> None:
    """Verify the optional Cloud Function v2 formats Monitoring, Budget, and generic Pub/Sub payloads."""
    import base64
    import importlib.util
    import json

    fn_path = INFRA_DIR / "modules" / "gcp_ops" / "functions" / "telegram_alerts" / "main.py"
    assert fn_path.is_file()
    spec = importlib.util.spec_from_file_location("awb_telegram_alerts_fn", fn_path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)

    incident_payload = base64.b64encode(
        json.dumps(
            {
                "incident": {
                    "policy_name": "awb Web Engine Uptime Check Failed",
                    "state": "open",
                    "condition_name": "Web Engine /healthz probe failing",
                    "resource_name": "awb-web-engine",
                    "summary": "Uptime check failed across regions",
                }
            }
        ).encode("utf-8")
    ).decode("ascii")
    kind, msg = module.format_pubsub_alert(incident_payload)
    assert kind == "monitoring_incident"
    assert "awb Web Engine Uptime Check Failed" in msg
    assert "awb-web-engine" in msg

    budget_payload = base64.b64encode(
        json.dumps(
            {
                "budgetDisplayName": "awb-free-tier-guardrail",
                "costAmount": 1.25,
                "budgetAmount": 2.0,
                "currencyCode": "USD",
                "alertThresholdExceeded": 0.5,
            }
        ).encode("utf-8")
    ).decode("ascii")
    kind, msg = module.format_pubsub_alert(budget_payload)
    assert kind == "billing_budget"
    assert "awb-free-tier-guardrail" in msg
    assert "50%" in msg

    plain_payload = base64.b64encode(b"manual test alert").decode("ascii")
    kind, msg = module.format_pubsub_alert(plain_payload)
    assert kind == "pubsub_ops_alert"
    assert "manual test alert" in msg
