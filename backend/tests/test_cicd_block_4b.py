"""Static guardrail and contract tests for Block 4B DevSecOps CI/CD pipeline."""

from __future__ import annotations

import tomllib
from pathlib import Path
from typing import Any

import yaml

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
WORKFLOW_PATH = REPO_ROOT / ".github" / "workflows" / "ci-cd.yml"
TRIVYIGNORE_PATH = REPO_ROOT / ".trivyignore"
PYPROJECT_PATH = REPO_ROOT / "backend" / "pyproject.toml"


def _load_workflow() -> tuple[str, dict[Any, Any]]:
    """Load and parse the GitHub Actions CI/CD workflow YAML."""
    assert WORKFLOW_PATH.is_file(), f"Missing workflow file: {WORKFLOW_PATH}"
    raw = WORKFLOW_PATH.read_text(encoding="utf-8")
    parsed = yaml.safe_load(raw)
    assert isinstance(parsed, dict)
    return raw, parsed


def _job_commands_blob(job: dict[str, Any]) -> str:
    """Flatten all step uses/run strings of a workflow job into one searchable string."""
    parts: list[str] = []
    for step in job.get("steps", []):
        if isinstance(step, dict):
            if "uses" in step:
                parts.append(str(step["uses"]))
            if "run" in step:
                parts.append(str(step["run"]))
            with_cfg = step.get("with")
            if isinstance(with_cfg, dict):
                for key, val in with_cfg.items():
                    parts.append(f"{key}={val}")
    return "\n".join(parts)


def test_cicd_workflow_and_trivyignore_exist_with_all_six_jobs() -> None:
    """Verify .trivyignore and .github/workflows/ci-cd.yml structure and triggers."""
    assert TRIVYIGNORE_PATH.is_file(), f"Missing Trivy ignore file: {TRIVYIGNORE_PATH}"
    trivyignore_content = TRIVYIGNORE_PATH.read_text(encoding="utf-8")
    assert "AVD-GCP-0066" in trivyignore_content
    assert "AVD-GCP-0007" not in trivyignore_content

    _, workflow = _load_workflow()
    # PyYAML parses unquoted 'on:' key as boolean True under YAML 1.1
    triggers = workflow.get("on") or workflow.get(True)
    assert isinstance(triggers, dict)
    assert "push" in triggers
    assert "pull_request" in triggers
    assert "workflow_dispatch" in triggers
    assert triggers["push"]["branches"] == ["main"]
    assert "main" in triggers["pull_request"]["branches"]
    assert "develop" in triggers["pull_request"]["branches"]

    workflow_concurrency = workflow.get("concurrency")
    assert isinstance(workflow_concurrency, dict)
    assert "github.ref" in str(workflow_concurrency.get("group"))
    assert "pull_request" in str(workflow_concurrency.get("cancel-in-progress"))

    jobs = workflow.get("jobs")
    assert isinstance(jobs, dict)
    expected_jobs = {
        "gitleaks",
        "backend-qa",
        "web-engine-qa",
        "admin-panel-qa",
        "trivy",
        "deploy-cloud-run",
    }
    assert expected_jobs.issubset(set(jobs.keys()))


def test_ci_qa_jobs_enforce_required_security_and_build_commands() -> None:
    """Verify each QA and scanning job runs the exact DevSecOps commands from Block 4B."""
    _, workflow = _load_workflow()
    jobs = workflow["jobs"]

    gitleaks_blob = _job_commands_blob(jobs["gitleaks"])
    assert "gitleaks detect" in gitleaks_blob

    backend_blob = _job_commands_blob(jobs["backend-qa"])
    for expected in (
        "uv sync --frozen",
        "ruff check",
        "bandit -r app",
        "pip-audit",
        "pytest",
    ):
        assert expected in backend_blob, f"Missing '{expected}' in backend-qa job"

    web_blob = _job_commands_blob(jobs["web-engine-qa"])
    for expected in ("npm ci", "npm test", "npm run build"):
        assert expected in web_blob, f"Missing '{expected}' in web-engine-qa job"

    admin_blob = _job_commands_blob(jobs["admin-panel-qa"])
    for expected in (
        "flutter pub get",
        "flutter analyze",
        "flutter test",
        "flutter build web --release --no-web-resources-cdn",
    ):
        assert expected in admin_blob, f"Missing '{expected}' in admin-panel-qa job"

    trivy_blob = _job_commands_blob(jobs["trivy"])
    assert "aquasecurity/trivy-action" in trivy_blob
    assert "scan-type=config" in trivy_blob
    assert "scan-ref=infra/" in trivy_blob
    assert "scan-type=image" in trivy_blob
    assert "trivyignores=.trivyignore" in trivy_blob
    assert "docker/setup-buildx-action" in trivy_blob
    assert "docker/build-push-action" in trivy_blob
    assert "type=gha" in trivy_blob


def test_runtime_dependencies_exclude_pip_audit_and_locust() -> None:
    """Ensure pip-audit and locust never bloat Cloud Run runtime dependencies."""
    pyproject = tomllib.loads(PYPROJECT_PATH.read_text(encoding="utf-8"))
    runtime_deps = [dep.lower() for dep in pyproject["project"]["dependencies"]]
    for excluded in ("pip-audit", "locust"):
        assert all(excluded not in dep for dep in runtime_deps), (
            f"'{excluded}' must stay outside [project].dependencies in backend/pyproject.toml"
        )


def test_deploy_cloud_run_uses_keyless_oidc_and_updates_all_four_services() -> None:
    """Verify CD job enforces keyless OIDC, forbids JSON keys, and updates all 4 services."""
    raw_yaml, workflow = _load_workflow()
    assert "credentials_json" not in raw_yaml

    deploy_job = workflow["jobs"]["deploy-cloud-run"]
    assert set(deploy_job["needs"]) == {
        "gitleaks",
        "backend-qa",
        "web-engine-qa",
        "admin-panel-qa",
        "trivy",
    }
    assert deploy_job["permissions"]["id-token"] == "write"
    assert deploy_job["concurrency"]["cancel-in-progress"] is False
    assert "refs/heads/main" in deploy_job["if"]
    assert "workflow_dispatch" in deploy_job["if"]

    deploy_blob = _job_commands_blob(deploy_job)
    assert "google-github-actions/auth@v2" in deploy_blob
    assert "workload_identity_provider=" in deploy_blob
    assert "docker/setup-buildx-action" in deploy_blob
    assert "docker/build-push-action" in deploy_blob
    assert "type=gha" in deploy_blob
    assert "git diff --name-only" in deploy_blob
    assert "PANEL_MODE=" not in deploy_blob
    assert "--timeout 900" not in deploy_blob
    assert (REPO_ROOT / ".github" / "CODEOWNERS").is_file()

    step_ifs = "\n".join(str(step.get("if", "")) for step in deploy_job.get("steps", []) if isinstance(step, dict))
    for output_name in ("backend", "web_engine", "admin_panel"):
        assert f"steps.changes.outputs.{output_name}" in step_ifs

    for service_suffix in ("backend", "web-engine", "admin-panel", "demo-admin-panel"):
        assert f"-{service_suffix}" in deploy_blob, (
            f"Missing Cloud Run service update for '{service_suffix}'"
        )
