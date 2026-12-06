"""Google Cloud Translation API v3 client using keyless GCP Metadata OIDC/OAuth tokens."""

from __future__ import annotations

import logging
import os
import re
from typing import Any

import httpx

from app.core.config import Settings
from app.core.exceptions import DomainError, ProviderExecutionError
from app.core.retry import execute_with_retry
from app.services.gcp_auth import GcpMetadataTokenProvider

logger = logging.getLogger(__name__)

_TRANSLATE_API_BASE = "https://translation.googleapis.com/v3"
_MAX_BATCH_ITEMS = 64
_MAX_BATCH_CODEPOINTS = 20000
_PROTECTED_TAG_RE = re.compile(
    r"(<(svg|style|code|pre)\b([^>]*)>.*?</\2>)",
    re.IGNORECASE | re.DOTALL,
)


def _protect_html_fragments(raw_html: str) -> tuple[str, dict[str, str]]:
    """Replace non-translatable blocks (<svg>, <style>, <code>, <pre>) with placeholders."""
    if not raw_html:
        return "", {}
    placeholders: dict[str, str] = {}

    def _sub(match: re.Match[str]) -> str:
        token = f'<span data-awb-tr-keep="{len(placeholders)}" translate="no"></span>'
        placeholders[token] = match.group(1)
        return token

    protected = _PROTECTED_TAG_RE.sub(_sub, raw_html)
    return protected, placeholders


def _restore_html_fragments(translated_html: str, placeholders: dict[str, str]) -> str:
    """Restore original <svg>, <style>, <code>, and <pre> fragments byte-for-byte."""
    if not placeholders:
        return translated_html
    restored = translated_html
    for token, original in placeholders.items():
        if token in restored:
            restored = restored.replace(token, original, 1)
        else:
            # Handle minor attribute reordering by Translation HTML parser if any.
            idx_match = re.search(r'data-awb-tr-keep="(\d+)"', token)
            if idx_match:
                idx = idx_match.group(1)
                loose_re = re.compile(
                    rf'<span[^>]*data-awb-tr-keep=["\']?{re.escape(idx)}["\']?[^>]*>.*?</span>',
                    re.IGNORECASE | re.DOTALL,
                )
                restored = loose_re.sub(lambda _m, orig=original: orig, restored, count=1)
    return restored


class TranslationService:
    """Lightweight async Google Cloud Translation API v3 client (500k chars/mo Always Free)."""

    def __init__(
        self,
        settings: Settings,
        *,
        token_provider: GcpMetadataTokenProvider | None = None,
        http_client: httpx.AsyncClient | None = None,
        access_token_override: str | None = None,
    ) -> None:
        self.settings = settings
        self._token_provider = token_provider or GcpMetadataTokenProvider(
            settings, http_client=http_client
        )
        self._http_client = http_client
        self._shared_http_client: httpx.AsyncClient | None = None
        self._access_token_override = access_token_override

    def set_shared_http_client(self, client: httpx.AsyncClient | None) -> None:
        """Attach or detach the lifespan-managed shared httpx.AsyncClient."""
        self._shared_http_client = client
        self._token_provider.set_shared_http_client(client)

    def is_available(self) -> bool:
        """Return True when GCP Cloud Translation v3 can be invoked cleanly."""
        if not self.settings.enable_gcp_translation:
            return False
        project_id = (self.settings.gcp_project_id or "").strip()
        if not project_id or project_id == "local-dev-project":
            return False
        if self._access_token_override:
            return True
        if self._http_client is not None and bool(os.environ.get("GCP_TRANSLATE_TEST_TOKEN")):
            return True
        return self._token_provider.is_enabled()

    async def _get_access_token(self) -> str:
        if self._access_token_override:
            return self._access_token_override
        test_tok = os.environ.get("GCP_TRANSLATE_TEST_TOKEN", "").strip()
        if test_tok and self._http_client is not None:
            return test_tok
        try:
            return await self._token_provider.get_access_token()
        except DomainError as exc:
            raise ProviderExecutionError(
                f"GCP Translation token acquisition failed: {exc}",
                details={"provider": "gcp_translation"},
            ) from exc

    async def _post_translate_batch(
        self,
        contents: list[str],
        *,
        source_locale: str,
        target_locale: str,
        mime_type: str,
    ) -> list[str]:
        project_id = self.settings.gcp_project_id.strip()
        location = (self.settings.gcp_translation_location or "global").strip() or "global"
        url = f"{_TRANSLATE_API_BASE}/projects/{project_id}/locations/{location}:translateText"
        access_token = await self._get_access_token()

        payload: dict[str, Any] = {
            "contents": contents,
            "mimeType": mime_type,
            "sourceLanguageCode": source_locale,
            "targetLanguageCode": target_locale,
        }
        headers = {
            "Authorization": f"Bearer {access_token}",
            "Content-Type": "application/json; charset=utf-8",
            "x-goog-user-project": project_id,
        }

        async def _send(client: httpx.AsyncClient) -> httpx.Response:
            return await execute_with_retry(
                lambda: client.post(url, json=payload, headers=headers)
            )

        try:
            active_client = self._http_client or self._shared_http_client
            if active_client is not None:
                resp = await _send(active_client)
            else:
                async with httpx.AsyncClient(
                    timeout=min(30.0, float(self.settings.request_timeout_seconds)),
                    trust_env=False,
                ) as client:
                    resp = await _send(client)
        except httpx.HTTPError as exc:
            raise ProviderExecutionError(
                f"GCP Translation request failed: {exc}",
                details={"provider": "gcp_translation"},
            ) from exc

        if resp.status_code >= 400:
            raise ProviderExecutionError(
                f"GCP Translation API returned HTTP {resp.status_code}: {resp.text[:240]}",
                details={"provider": "gcp_translation"},
            )

        data = resp.json()
        translations = data.get("translations")
        if not isinstance(translations, list) or len(translations) != len(contents):
            raise ProviderExecutionError(
                "GCP Translation API returned unexpected translations count.",
                details={"provider": "gcp_translation"},
            )
        return [str(item.get("translatedText") or "") for item in translations]

    async def translate_texts(
        self,
        texts: list[str],
        *,
        source_locale: str,
        target_locale: str,
        mime_type: str = "text/plain",
    ) -> list[str]:
        """Translate a list of strings while preserving empty positions and chunking safely."""
        if not texts or source_locale == target_locale:
            return list(texts)

        non_empty_indices: list[int] = []
        non_empty_values: list[str] = []
        for idx, val in enumerate(texts):
            if isinstance(val, str) and val.strip():
                non_empty_indices.append(idx)
                non_empty_values.append(val)

        if not non_empty_values:
            return list(texts)

        translated_values: list[str] = []
        batch: list[str] = []
        batch_chars = 0

        for item in non_empty_values:
            item_len = len(item)
            if batch and (
                len(batch) >= _MAX_BATCH_ITEMS
                or batch_chars + item_len > _MAX_BATCH_CODEPOINTS
            ):
                translated_values.extend(
                    await self._post_translate_batch(
                        batch,
                        source_locale=source_locale,
                        target_locale=target_locale,
                        mime_type=mime_type,
                    )
                )
                batch = []
                batch_chars = 0
            batch.append(item)
            batch_chars += item_len

        if batch:
            translated_values.extend(
                await self._post_translate_batch(
                    batch,
                    source_locale=source_locale,
                    target_locale=target_locale,
                    mime_type=mime_type,
                )
            )

        result = list(texts)
        for orig_idx, tr_val in zip(non_empty_indices, translated_values, strict=True):
            result[orig_idx] = tr_val
        return result

    async def translate_html_blocks(
        self,
        html_list: list[str],
        *,
        source_locale: str,
        target_locale: str,
    ) -> list[str]:
        """Translate HTML blocks preserving tags, .awb-* classes, <svg>, <style>, <code>, and <pre>."""
        if not html_list or source_locale == target_locale:
            return list(html_list)

        protected_list: list[str] = []
        placeholder_maps: list[dict[str, str]] = []
        for raw_html in html_list:
            prot, pmap = _protect_html_fragments(raw_html)
            protected_list.append(prot)
            placeholder_maps.append(pmap)

        translated = await self.translate_texts(
            protected_list,
            source_locale=source_locale,
            target_locale=target_locale,
            mime_type="text/html",
        )
        return [
            _restore_html_fragments(tr_html, pmap)
            for tr_html, pmap in zip(translated, placeholder_maps, strict=True)
        ]
