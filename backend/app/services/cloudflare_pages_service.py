"""Direct-upload deployer for Cloudflare Pages using pure-Python BLAKE3 hashing."""

from __future__ import annotations

import base64
import json
import struct
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import httpx

from app.core.config import Settings
from app.core.exceptions import DomainError

_OUT_LEN = 32
_BLOCK_LEN = 64
_CHUNK_LEN = 1024

_CHUNK_START = 1 << 0
_CHUNK_END = 1 << 1
_PARENT = 1 << 2
_ROOT = 1 << 3

_IV: tuple[int, ...] = (
    0x6A09E667,
    0xBB67AE85,
    0x3C6EF372,
    0xA54FF53A,
    0x510E527F,
    0x9B05688C,
    0x1F83D9AB,
    0x5BE0CD19,
)

_MSG_PERMUTATION: tuple[int, ...] = (
    2,
    6,
    3,
    10,
    7,
    0,
    4,
    13,
    1,
    11,
    12,
    5,
    9,
    14,
    15,
    8,
)


def _rotr32(x: int, n: int) -> int:
    return ((x >> n) | (x << (32 - n))) & 0xFFFFFFFF


def _g(
    state: list[int],
    a: int,
    b: int,
    c: int,
    d: int,
    mx: int,
    my: int,
) -> None:
    state[a] = (state[a] + state[b] + mx) & 0xFFFFFFFF
    state[d] = _rotr32(state[d] ^ state[a], 16)
    state[c] = (state[c] + state[d]) & 0xFFFFFFFF
    state[b] = _rotr32(state[b] ^ state[c], 12)
    state[a] = (state[a] + state[b] + my) & 0xFFFFFFFF
    state[d] = _rotr32(state[d] ^ state[a], 8)
    state[c] = (state[c] + state[d]) & 0xFFFFFFFF
    state[b] = _rotr32(state[b] ^ state[c], 7)


def _round_fn(state: list[int], m: list[int]) -> None:
    _g(state, 0, 4, 8, 12, m[0], m[1])
    _g(state, 1, 5, 9, 13, m[2], m[3])
    _g(state, 2, 6, 10, 14, m[4], m[5])
    _g(state, 3, 7, 11, 15, m[6], m[7])
    _g(state, 0, 5, 10, 15, m[8], m[9])
    _g(state, 1, 6, 11, 12, m[10], m[11])
    _g(state, 2, 7, 8, 13, m[12], m[13])
    _g(state, 3, 4, 9, 14, m[14], m[15])


def _compress(
    cv: list[int],
    block_words: list[int],
    counter: int,
    block_len: int,
    flags: int,
) -> list[int]:
    state = [
        cv[0],
        cv[1],
        cv[2],
        cv[3],
        cv[4],
        cv[5],
        cv[6],
        cv[7],
        _IV[0],
        _IV[1],
        _IV[2],
        _IV[3],
        counter & 0xFFFFFFFF,
        (counter >> 32) & 0xFFFFFFFF,
        block_len,
        flags,
    ]
    m = list(block_words)
    for round_idx in range(7):
        _round_fn(state, m)
        if round_idx < 6:
            m = [m[i] for i in _MSG_PERMUTATION]
    for i in range(8):
        state[i] ^= state[i + 8]
        state[i + 8] ^= cv[i]
    return state


def _words_from_bytes(block: bytes) -> list[int]:
    padded = block.ljust(_BLOCK_LEN, b"\x00")
    return list(struct.unpack("<16I", padded))


def _parent_cv(
    left_cv: list[int],
    right_cv: list[int],
    *,
    is_root: bool = False,
) -> list[int]:
    block_words = list(left_cv[:8]) + list(right_cv[:8])
    flags = _PARENT | (_ROOT if is_root else 0)
    return _compress(list(_IV), block_words, 0, _BLOCK_LEN, flags)[:8]


def _chunk_cv(
    chunk_bytes: bytes,
    chunk_counter: int,
    *,
    single_chunk: bool,
) -> list[int]:
    if not chunk_bytes:
        words = _words_from_bytes(b"")
        flags = _CHUNK_START | _CHUNK_END | (_ROOT if single_chunk else 0)
        return _compress(list(_IV), words, chunk_counter, 0, flags)[:8]

    cv = list(_IV)
    num_blocks = (len(chunk_bytes) + _BLOCK_LEN - 1) // _BLOCK_LEN
    for block_idx in range(num_blocks):
        start = block_idx * _BLOCK_LEN
        block = chunk_bytes[start : start + _BLOCK_LEN]
        flags = 0
        if block_idx == 0:
            flags |= _CHUNK_START
        if block_idx == num_blocks - 1:
            flags |= _CHUNK_END
            if single_chunk:
                flags |= _ROOT
        cv = _compress(
            cv,
            _words_from_bytes(block),
            chunk_counter,
            len(block),
            flags,
        )[:8]
    return cv


def blake3_hex(data: bytes) -> str:
    """Compute a 256-bit (64 hex chars) BLAKE3 digest in pure Python."""
    if len(data) <= _CHUNK_LEN:
        root_words = _chunk_cv(data, 0, single_chunk=True)
        return struct.pack("<8I", *root_words).hex()

    cv_stack: list[list[int]] = []
    for chunk_idx, offset in enumerate(range(0, len(data), _CHUNK_LEN)):
        chunk = data[offset : offset + _CHUNK_LEN]
        new_cv = _chunk_cv(chunk, chunk_idx, single_chunk=False)
        total_chunks = chunk_idx + 1
        while (total_chunks & 1) == 0:
            left_cv = cv_stack.pop()
            is_last_chunk = offset + _CHUNK_LEN >= len(data)
            is_root_merge = is_last_chunk and len(cv_stack) == 0
            new_cv = _parent_cv(left_cv, new_cv, is_root=is_root_merge)
            total_chunks >>= 1
        cv_stack.append(new_cv)

    while len(cv_stack) > 1:
        right_cv = cv_stack.pop()
        left_cv = cv_stack.pop()
        is_root_merge = len(cv_stack) == 0
        cv_stack.append(_parent_cv(left_cv, right_cv, is_root=is_root_merge))

    return struct.pack("<8I", *cv_stack[0]).hex()


def compute_cf_asset_hash(content: bytes, path: str) -> str:
    """Compute Cloudflare Pages 32-hex asset key: BLAKE3(base64(bytes) + ext_no_dot)[:32]."""
    ext = Path(path).suffix.lstrip(".")
    encoded = base64.b64encode(content).decode("ascii")
    payload = f"{encoded}{ext}".encode()
    return blake3_hex(payload)[:_OUT_LEN]


@dataclass
class CloudflareDeployResult:
    """Summary of a completed Cloudflare Pages Direct Upload deployment."""

    project_name: str
    deployment_id: str
    deployment_url: str
    uploaded_files: int
    total_files: int


class CloudflarePagesDeployer:
    """Publishes exported static site bundles directly to Cloudflare Pages via REST API."""

    def __init__(
        self,
        settings: Settings,
        http_client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._http_client = http_client

    def is_configured(self) -> bool:
        """Return True when Cloudflare Account ID and API Token are available in settings."""
        return bool(
            (self._settings.cloudflare_account_id or "").strip()
            and (self._settings.cloudflare_api_token or "").strip()
        )

    async def _request(
        self,
        method: str,
        url: str,
        *,
        headers: dict[str, str],
        json_body: Any = None,
        files: Any = None,
    ) -> dict[str, Any]:
        try:
            if self._http_client is not None:
                resp = await self._http_client.request(
                    method,
                    url,
                    headers=headers,
                    json=json_body,
                    files=files,
                )
            else:
                async with httpx.AsyncClient(
                    timeout=self._settings.request_timeout_seconds,
                    trust_env=False,
                ) as client:
                    resp = await client.request(
                        method,
                        url,
                        headers=headers,
                        json=json_body,
                        files=files,
                    )
        except httpx.HTTPError as exc:
            raise DomainError(
                f"Cloudflare Pages API request failed ({url}): {exc}",
                status_code=502,
                error_code="cloudflare_pages_deploy_failed",
            ) from exc

        if resp.status_code >= 400:
            raise DomainError(
                f"Cloudflare Pages API returned HTTP {resp.status_code} for {url}.",
                status_code=502,
                error_code="cloudflare_pages_deploy_failed",
            )

        data = resp.json()
        if not isinstance(data, dict) or data.get("success") is False:
            raise DomainError(
                f"Cloudflare Pages API reported failure for {url}: {data!r}",
                status_code=502,
                error_code="cloudflare_pages_deploy_failed",
            )
        return data

    async def deploy_static_files(
        self,
        *,
        project_name: str,
        files: dict[str, tuple[bytes, str]],
        branch: str = "main",
    ) -> CloudflareDeployResult:
        """Execute Cloudflare Pages 5-step Direct Upload deployment."""
        if not self.is_configured():
            raise DomainError(
                "Cloudflare credentials are not configured.",
                status_code=400,
                error_code="cloudflare_pages_deploy_failed",
            )

        account_id = (self._settings.cloudflare_account_id or "").strip()
        api_token = (self._settings.cloudflare_api_token or "").strip()
        base_url = self._settings.cloudflare_api_base_url.rstrip("/")
        token_headers = {"Authorization": f"Bearer {api_token}"}

        # 1. Fetch short-lived upload JWT
        upload_token_resp = await self._request(
            "GET",
            f"{base_url}/accounts/{account_id}/pages/projects/{project_name}/upload-token",
            headers=token_headers,
        )
        jwt_token = str((upload_token_resp.get("result") or {}).get("jwt") or "").strip()
        if not jwt_token:
            raise DomainError(
                "Cloudflare Pages upload-token response omitted jwt.",
                status_code=502,
                error_code="cloudflare_pages_deploy_failed",
            )
        jwt_headers = {"Authorization": f"Bearer {jwt_token}"}

        # 2. Compute BLAKE3 asset hashes and manifest mapping
        manifest: dict[str, str] = {}
        assets_by_hash: dict[str, tuple[bytes, str]] = {}
        for raw_path, (content_bytes, content_type) in files.items():
            norm_path = "/" + raw_path.lstrip("/")
            asset_hash = compute_cf_asset_hash(content_bytes, norm_path)
            manifest[norm_path] = asset_hash
            assets_by_hash[asset_hash] = (content_bytes, content_type)

        all_hashes = list(assets_by_hash.keys())

        # 3. Check missing asset hashes on Cloudflare edge
        check_resp = await self._request(
            "POST",
            f"{base_url}/pages/assets/check-missing",
            headers=jwt_headers,
            json_body={"hashes": all_hashes},
        )
        raw_missing = check_resp.get("result")
        missing_hashes = [str(h) for h in raw_missing] if isinstance(raw_missing, list) else all_hashes

        # 4. Upload missing assets in base64 chunks
        uploaded_count = 0
        batch: list[dict[str, Any]] = []
        batch_bytes = 0
        for asset_hash in missing_hashes:
            if asset_hash not in assets_by_hash:
                continue
            raw_bytes, content_type = assets_by_hash[asset_hash]
            b64_str = base64.b64encode(raw_bytes).decode("ascii")
            entry = {
                "key": asset_hash,
                "value": b64_str,
                "metadata": {"contentType": content_type},
                "base64": True,
            }
            if batch and batch_bytes + len(b64_str) > 20_000_000:
                await self._request(
                    "POST",
                    f"{base_url}/pages/assets/upload",
                    headers=jwt_headers,
                    json_body=batch,
                )
                uploaded_count += len(batch)
                batch = []
                batch_bytes = 0
            batch.append(entry)
            batch_bytes += len(b64_str)

        if batch:
            await self._request(
                "POST",
                f"{base_url}/pages/assets/upload",
                headers=jwt_headers,
                json_body=batch,
            )
            uploaded_count += len(batch)

        # 5. Upsert all manifest hashes into the deployment session
        await self._request(
            "POST",
            f"{base_url}/pages/assets/upsert-hashes",
            headers=jwt_headers,
            json_body={"hashes": all_hashes},
        )

        # 6. Finalize deployment with multipart manifest
        deploy_resp = await self._request(
            "POST",
            f"{base_url}/accounts/{account_id}/pages/projects/{project_name}/deployments",
            headers=token_headers,
            files={
                "manifest": (None, json.dumps(manifest), "application/json"),
                "branch": (None, branch),
            },
        )
        result_obj = deploy_resp.get("result") or {}
        return CloudflareDeployResult(
            project_name=project_name,
            deployment_id=str(result_obj.get("id") or ""),
            deployment_url=str(result_obj.get("url") or ""),
            uploaded_files=uploaded_count,
            total_files=len(files),
        )
