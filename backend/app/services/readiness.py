"""Shared provider and capability readiness validation helpers."""

from __future__ import annotations

import ipaddress
import os
from typing import Any
from urllib.parse import urlparse

from app.core.config import Settings
from app.schemas.common import DecisionProvider, GenerativeProvider, SecretProviderKey


def _resolve_secret(
    settings: Settings,
    vault_service: Any | None,
    key: SecretProviderKey,
) -> str | None:
    if vault_service is not None:
        return vault_service.get_secret_value(key)
    return getattr(settings, key.value, None)


def is_valid_http_url(url: str | None) -> bool:
    """Return True when url is an http/https URL with a valid network location."""
    if not url:
        return False
    parsed = urlparse(url.strip())
    return parsed.scheme in {"http", "https"} and bool(parsed.netloc)


def is_valid_ollama_url(url: str | None) -> bool:
    """Validate Ollama URL, rejecting loopback hosts when running in Cloud Run."""
    if not is_valid_http_url(url):
        return False
    if os.environ.get("K_SERVICE"):
        host = (urlparse((url or "").strip()).hostname or "").lower().strip("[]")
        if host == "localhost":
            return False
        try:
            addr = ipaddress.ip_address(host)
        except ValueError:
            addr = None
        if addr is not None and (addr.is_loopback or addr.is_unspecified):
            return False
    return True


def check_connection_ready(
    provider: str,
    *,
    endpoint_url: str | None = None,
    model_name: str | None = None,
    api_key: str | None = None,
    cloudflare_account_id: str | None = None,
    gcp_project_id: str | None = None,
    settings: Settings | None = None,
) -> tuple[bool, list[str]]:
    """Return (ready, missing_requirements) for an independent named connection."""
    missing: list[str] = []
    prov = provider.strip().lower()
    if not (model_name or "").strip():
        missing.append("MODEL_NAME")

    if prov in {
        GenerativeProvider.GEMINI_AI_STUDIO.value,
        DecisionProvider.GEMINI_DECISIONS.value,
    }:
        if not (api_key or "").strip():
            missing.append("GEMINI_API_KEY")
    elif prov == GenerativeProvider.VERTEX_AI.value:
        project_id = (
            (gcp_project_id or "").strip()
            or ((settings.gcp_project_id if settings else "") or "").strip()
        )
        if not project_id or project_id == "local-dev-project":
            missing.append("GCP_PROJECT_ID")
    elif prov in {
        GenerativeProvider.OLLAMA_LOCAL.value,
        DecisionProvider.OLLAMA_LOCAL.value,
    }:
        if not is_valid_ollama_url(endpoint_url):
            missing.append("OLLAMA_BASE_URL")
    elif prov == GenerativeProvider.BYOK_OPENAI_COMPATIBLE.value:
        if not (api_key or "").strip():
            missing.append("BYOK_API_KEY")
        if not is_valid_http_url(endpoint_url):
            missing.append("BYOK_OPENAI_BASE_URL")
    elif prov == DecisionProvider.CLOUDFLARE_CLEF.value:
        if not (cloudflare_account_id or "").strip():
            missing.append("CLOUDFLARE_ACCOUNT_ID")
        if not (api_key or "").strip():
            missing.append("CLOUDFLARE_API_TOKEN")
    elif prov == DecisionProvider.JEV_API.value:
        if not (api_key or "").strip():
            missing.append("JEV_API_KEY")
        if not is_valid_http_url(endpoint_url):
            missing.append("JEV_API_URL")

    return len(missing) == 0, missing


def check_generative_provider_ready(
    settings: Settings,
    provider: GenerativeProvider,
    *,
    vault_service: Any | None = None,
) -> tuple[bool, list[str]]:
    """Return (ready, missing_keys) for a legacy/fallback Creation or Web generative provider."""
    missing: list[str] = []
    if provider == GenerativeProvider.GEMINI_AI_STUDIO:
        if not (_resolve_secret(settings, vault_service, SecretProviderKey.GEMINI_API_KEY) or "").strip():
            missing.append("GEMINI_API_KEY")
    elif provider == GenerativeProvider.VERTEX_AI:
        project_id = (settings.gcp_project_id or "").strip()
        if not project_id or project_id == "local-dev-project":
            missing.append("GCP_PROJECT_ID")
    elif provider == GenerativeProvider.OLLAMA_LOCAL:
        if not is_valid_ollama_url(settings.ollama_base_url):
            missing.append("OLLAMA_BASE_URL")
    elif provider == GenerativeProvider.BYOK_OPENAI_COMPATIBLE:
        if not (_resolve_secret(settings, vault_service, SecretProviderKey.BYOK_API_KEY) or "").strip():
            missing.append("BYOK_API_KEY")
        if not is_valid_http_url(settings.byok_openai_base_url):
            missing.append("BYOK_OPENAI_BASE_URL")
    return len(missing) == 0, missing


def check_decision_provider_ready(
    settings: Settings,
    provider: DecisionProvider,
    *,
    vault_service: Any | None = None,
) -> tuple[bool, list[str]]:
    """Return (ready, missing_keys) for a Decision Evaluator (System 1) provider."""
    missing: list[str] = []
    if provider == DecisionProvider.GEMINI_DECISIONS:
        if not (_resolve_secret(settings, vault_service, SecretProviderKey.GEMINI_API_KEY) or "").strip():
            missing.append("GEMINI_API_KEY")
    elif provider == DecisionProvider.CLOUDFLARE_CLEF:
        if not (_resolve_secret(settings, vault_service, SecretProviderKey.CLOUDFLARE_ACCOUNT_ID) or "").strip():
            missing.append("CLOUDFLARE_ACCOUNT_ID")
        if not (_resolve_secret(settings, vault_service, SecretProviderKey.CLOUDFLARE_API_TOKEN) or "").strip():
            missing.append("CLOUDFLARE_API_TOKEN")
    elif provider == DecisionProvider.JEV_API:
        if not (_resolve_secret(settings, vault_service, SecretProviderKey.JEV_API_KEY) or "").strip():
            missing.append("JEV_API_KEY")
        if not is_valid_http_url(settings.jev_api_url):
            missing.append("JEV_API_URL")
    elif provider == DecisionProvider.OLLAMA_LOCAL and not is_valid_ollama_url(
        settings.ollama_base_url
    ):
        missing.append("OLLAMA_BASE_URL")
    return len(missing) == 0, missing
