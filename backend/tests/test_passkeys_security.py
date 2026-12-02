"""Comprehensive cryptographic and security tests for zero-config WebAuthn Passkeys."""

from __future__ import annotations

import base64
import hashlib
import json
from pathlib import Path
from typing import Any

import httpx
import pytest
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, padding, rsa
from cryptography.hazmat.primitives.asymmetric.ed25519 import (
    Ed25519PrivateKey,
    Ed25519PublicKey,
)
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.services.site_service import from_firestore_fields, to_firestore_fields
from tests.helpers import install_fake_oidc_admin

REPO_ROOT = Path(__file__).resolve().parents[2]


def _b64u(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64u_dec(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * ((-len(text)) % 4))


def _cbor_head(major: int, val: int) -> bytes:
    if val < 24:
        return bytes([(major << 5) | val])
    if val <= 0xFF:
        return bytes([(major << 5) | 24, val])
    if val <= 0xFFFF:
        return bytes([(major << 5) | 25]) + val.to_bytes(2, "big")
    return bytes([(major << 5) | 26]) + val.to_bytes(4, "big")


def _cbor_encode(val: Any) -> bytes:
    if isinstance(val, bool):
        return b"\xf5" if val else b"\xf4"
    if isinstance(val, int):
        if val >= 0:
            return _cbor_head(0, val)
        return _cbor_head(1, -1 - val)
    if isinstance(val, bytes):
        return _cbor_head(2, len(val)) + val
    if isinstance(val, str):
        raw = val.encode("utf-8")
        return _cbor_head(3, len(raw)) + raw
    if isinstance(val, list):
        return _cbor_head(4, len(val)) + b"".join(_cbor_encode(x) for x in val)
    if isinstance(val, dict):
        out = bytearray(_cbor_head(5, len(val)))
        for k, v in val.items():
            out.extend(_cbor_encode(k))
            out.extend(_cbor_encode(v))
        return bytes(out)
    raise TypeError(f"Unsupported test CBOR type: {type(val)}")


def _make_cose_key(pub_key: Any, *, alg_override: int | None = None) -> dict[int, Any]:
    if isinstance(pub_key, ec.EllipticCurvePublicKey):
        nums = pub_key.public_numbers()
        return {
            1: 2,
            3: alg_override if alg_override is not None else -7,
            -1: 1,
            -2: nums.x.to_bytes(32, "big"),
            -3: nums.y.to_bytes(32, "big"),
        }
    if isinstance(pub_key, rsa.RSAPublicKey):
        nums = pub_key.public_numbers()
        n_bytes = nums.n.to_bytes((nums.n.bit_length() + 7) // 8, "big")
        e_bytes = nums.e.to_bytes((nums.e.bit_length() + 7) // 8, "big")
        return {
            1: 3,
            3: alg_override if alg_override is not None else -257,
            -1: n_bytes,
            -2: e_bytes,
        }
    if isinstance(pub_key, Ed25519PublicKey):
        raw = pub_key.public_bytes(
            encoding=serialization.Encoding.Raw,
            format=serialization.PublicFormat.Raw,
        )
        return {
            1: 1,
            3: alg_override if alg_override is not None else -8,
            -1: 6,
            -2: raw,
        }
    raise TypeError("Unsupported public key")


def _sign_assertion(priv_key: Any, signed_data: bytes) -> bytes:
    if isinstance(priv_key, ec.EllipticCurvePrivateKey):
        return priv_key.sign(signed_data, ec.ECDSA(hashes.SHA256()))
    if isinstance(priv_key, rsa.RSAPrivateKey):
        return priv_key.sign(signed_data, padding.PKCS1v15(), hashes.SHA256())
    if isinstance(priv_key, Ed25519PrivateKey):
        return priv_key.sign(signed_data)
    raise TypeError("Unsupported private key")


def _build_attestation(
    *,
    rp_id: str,
    cred_id: bytes,
    cose_key: dict[int, Any],
    flags: int = 0x45,
    sign_count: int = 0,
    trailing: bytes = b"",
) -> bytes:
    auth_data = (
        hashlib.sha256(rp_id.encode("utf-8")).digest()
        + bytes([flags])
        + sign_count.to_bytes(4, "big")
        + (b"\x00" * 16)
        + len(cred_id).to_bytes(2, "big")
        + cred_id
        + _cbor_encode(cose_key)
        + trailing
    )
    return _cbor_encode({"fmt": "none", "attStmt": {}, "authData": auth_data})


def _make_app(
    *,
    environment: str = "production",
    public_base_domain: str = "flm33p.com",
    allowed_emails: str = "admin@flm33p.com",
    admin_panel_sa: str = "awb-admin-panel-sa@proj.iam.gserviceaccount.com",
    secret_vault_key: str = "super-secret-vault-key-32-chars!!",
) -> tuple[Any, dict[str, str]]:
    settings = Settings(
        environment=environment,
        gcp_project_id="proj-passkey-test",
        secret_vault_key=secret_vault_key,
        public_base_domain=public_base_domain,
        admin_allowed_emails=allowed_emails,
        admin_panel_service_account_email=admin_panel_sa,
        require_oidc_auth=True,
    )
    app = create_app(settings)
    headers = install_fake_oidc_admin(app, admin_email="admin@flm33p.com")
    return app, headers


@pytest.mark.parametrize(
    "key_factory",
    [
        lambda: ec.generate_private_key(ec.SECP256R1()),
        lambda: rsa.generate_private_key(public_exponent=65537, key_size=2048),
        lambda: Ed25519PrivateKey.generate(),
    ],
    ids=["ES256", "RS256", "EdDSA"],
)
def test_passkey_register_login_verify_and_revoke_all_algorithms(key_factory) -> None:
    """Verify full WebAuthn registration, Ed25519 JWT verification, and revocation."""
    app, headers = _make_app()
    client = TestClient(app)
    priv = key_factory()
    cred_id = b"cred-id-bytes-123456"
    rp_id = "studio.flm33p.com"
    origin = f"https://{rp_id}"

    # Register options (ignores spoofed X-Forwarded-Host because PUBLIC_BASE_DOMAIN pins rp_id)
    reg_opts = client.post(
        "/api/v1/admin/passkeys/register/options",
        headers={**headers, "X-Forwarded-Host": "evil.attacker.com"},
        json={"label": "YubiKey 5"},
    )
    assert reg_opts.status_code == 200
    opts = reg_opts.json()
    assert opts["rp_id"] == rp_id

    client_data_reg = json.dumps(
        {
            "type": "webauthn.create",
            "challenge": opts["challenge"],
            "origin": origin,
            "crossOrigin": False,
        }
    ).encode("utf-8")
    att_obj = _build_attestation(
        rp_id=rp_id,
        cred_id=cred_id,
        cose_key=_make_cose_key(priv.public_key()),
    )
    reg_verify = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={
            "challenge_id": opts["challenge_id"],
            "label": "YubiKey 5",
            "id": _b64u(cred_id),
            "client_data_json": _b64u(client_data_reg),
            "attestation_object": _b64u(att_obj),
            "transports": ["usb"],
        },
    )
    assert reg_verify.status_code == 200
    created_item = reg_verify.json()
    assert created_item["email"] == "admin@flm33p.com"
    assert created_item["label"] == "YubiKey 5"

    # Status exposes public Ed25519 JWK and active credential hash
    status_resp = client.get("/api/v1/admin/passkeys/status", headers=headers)
    assert status_resp.status_code == 200
    status_data = status_resp.json()
    assert status_data["enabled"] is True
    assert status_data["has_credentials"] is True
    assert created_item["passkey_id"] in status_data["active_credential_hashes"]
    jwk = status_data["jwks"][0]
    assert jwk["kty"] == "OKP"
    assert jwk["crv"] == "Ed25519"

    # Login ceremony
    login_opts_resp = client.post(
        "/api/v1/admin/passkeys/login/options",
        headers={**headers, "X-Forwarded-Host": "evil.attacker.com"},
    )
    assert login_opts_resp.status_code == 200
    login_opts = login_opts_resp.json()
    assert login_opts["rp_id"] == rp_id
    assert "allow_credentials" not in login_opts

    client_data_get = json.dumps(
        {
            "type": "webauthn.get",
            "challenge": login_opts["challenge"],
            "origin": origin,
            "crossOrigin": False,
        }
    ).encode("utf-8")
    auth_data_get = (
        hashlib.sha256(rp_id.encode("utf-8")).digest()
        + bytes([0x05])
        + (1).to_bytes(4, "big")
    )
    signed = auth_data_get + hashlib.sha256(client_data_get).digest()
    sig = _sign_assertion(priv, signed)

    login_verify = client.post(
        "/api/v1/admin/passkeys/login/verify",
        headers=headers,
        json={
            "challenge_id": login_opts["challenge_id"],
            "id": _b64u(cred_id),
            "client_data_json": _b64u(client_data_get),
            "authenticator_data": _b64u(auth_data_get),
            "signature": _b64u(sig),
        },
    )
    assert login_verify.status_code == 200
    jwt_token = login_verify.json()["session_token"]

    # Verify Ed25519 signature using public JWK from /status
    h_b64, p_b64, s_b64 = jwt_token.split(".")
    pub_ed = Ed25519PublicKey.from_public_bytes(_b64u_dec(jwk["x"]))
    pub_ed.verify(_b64u_dec(s_b64), f"{h_b64}.{p_b64}".encode("ascii"))
    claims = json.loads(_b64u_dec(p_b64))
    assert claims["email"] == "admin@flm33p.com"
    assert claims["cid"] == created_item["passkey_id"]

    # Replay of same login challenge must fail
    replay = client.post(
        "/api/v1/admin/passkeys/login/verify",
        headers=headers,
        json={
            "challenge_id": login_opts["challenge_id"],
            "id": _b64u(cred_id),
            "client_data_json": _b64u(client_data_get),
            "authenticator_data": _b64u(auth_data_get),
            "signature": _b64u(sig),
        },
    )
    assert replay.status_code == 401

    # Revoke passkey removes it from active_credential_hashes immediately
    del_resp = client.delete(
        f"/api/v1/admin/passkeys/{created_item['passkey_id']}",
        headers=headers,
    )
    assert del_resp.status_code == 200
    status_after = client.get("/api/v1/admin/passkeys/status", headers=headers).json()
    assert status_after["has_credentials"] is False
    assert status_after["active_credential_hashes"] == []


def test_passkey_rejects_webauthn_forgeries_and_clone_regression() -> None:
    """Reject missing AT/UV flags, trailing CBOR, weak RSA, mismatched ID, and signCount regression."""
    app, headers = _make_app()
    client = TestClient(app)
    rp_id = "studio.flm33p.com"
    origin = f"https://{rp_id}"
    priv = ec.generate_private_key(ec.SECP256R1())
    cred_id = b"valid-cred-1234"

    def start_reg() -> dict[str, Any]:
        return client.post(
            "/api/v1/admin/passkeys/register/options",
            headers=headers,
            json={"label": "Device"},
        ).json()

    # 1. Missing AT flag (0x05 instead of 0x45)
    o = start_reg()
    cd = _b64u(
        json.dumps({"type": "webauthn.create", "challenge": o["challenge"], "origin": origin}).encode()
    )
    bad_at = _build_attestation(
        rp_id=rp_id, cred_id=cred_id, cose_key=_make_cose_key(priv.public_key()), flags=0x05
    )
    r = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={"challenge_id": o["challenge_id"], "id": _b64u(cred_id), "client_data_json": cd, "attestation_object": _b64u(bad_at)},
    )
    assert r.status_code == 401

    # 2. Trailing unparsed bytes in authData when ED flag is not set
    o = start_reg()
    cd = _b64u(
        json.dumps({"type": "webauthn.create", "challenge": o["challenge"], "origin": origin}).encode()
    )
    bad_trail = _build_attestation(
        rp_id=rp_id,
        cred_id=cred_id,
        cose_key=_make_cose_key(priv.public_key()),
        trailing=b"\x01\x02",
    )
    r = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={"challenge_id": o["challenge_id"], "id": _b64u(cred_id), "client_data_json": cd, "attestation_object": _b64u(bad_trail)},
    )
    assert r.status_code == 401

    # 3. Mismatched credential ID vs attested authData
    o = start_reg()
    cd = _b64u(
        json.dumps({"type": "webauthn.create", "challenge": o["challenge"], "origin": origin}).encode()
    )
    ok_att = _build_attestation(
        rp_id=rp_id, cred_id=cred_id, cose_key=_make_cose_key(priv.public_key())
    )
    r = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={"challenge_id": o["challenge_id"], "id": _b64u(b"different-id"), "client_data_json": cd, "attestation_object": _b64u(ok_att)},
    )
    assert r.status_code == 401

    # 4. Weak 1024-bit RSA key rejected
    o = start_reg()
    cd = _b64u(
        json.dumps({"type": "webauthn.create", "challenge": o["challenge"], "origin": origin}).encode()
    )
    weak_rsa = rsa.generate_private_key(public_exponent=65537, key_size=1024)
    weak_att = _build_attestation(
        rp_id=rp_id, cred_id=cred_id, cose_key=_make_cose_key(weak_rsa.public_key())
    )
    r = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={"challenge_id": o["challenge_id"], "id": _b64u(cred_id), "client_data_json": cd, "attestation_object": _b64u(weak_att)},
    )
    assert r.status_code == 401

    # 5. Valid registration with signCount=5, then clone regression signCount=4 fails
    o = start_reg()
    cd = _b64u(
        json.dumps({"type": "webauthn.create", "challenge": o["challenge"], "origin": origin}).encode()
    )
    att_sc5 = _build_attestation(
        rp_id=rp_id, cred_id=cred_id, cose_key=_make_cose_key(priv.public_key()), sign_count=5
    )
    ok_reg = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={"challenge_id": o["challenge_id"], "id": _b64u(cred_id), "client_data_json": cd, "attestation_object": _b64u(att_sc5)},
    )
    assert ok_reg.status_code == 200

    lo = client.post("/api/v1/admin/passkeys/login/options", headers=headers).json()
    cd_get = json.dumps({"type": "webauthn.get", "challenge": lo["challenge"], "origin": origin}).encode()
    ad_sc4 = hashlib.sha256(rp_id.encode()).digest() + bytes([0x05]) + (4).to_bytes(4, "big")
    sig4 = _sign_assertion(priv, ad_sc4 + hashlib.sha256(cd_get).digest())
    clone_resp = client.post(
        "/api/v1/admin/passkeys/login/verify",
        headers=headers,
        json={
            "challenge_id": lo["challenge_id"],
            "id": _b64u(cred_id),
            "client_data_json": _b64u(cd_get),
            "authenticator_data": _b64u(ad_sc4),
            "signature": _b64u(sig4),
        },
    )
    assert clone_resp.status_code == 401

    # 6. Wrong origin fails
    lo2 = client.post("/api/v1/admin/passkeys/login/options", headers=headers).json()
    cd_evil = json.dumps({"type": "webauthn.get", "challenge": lo2["challenge"], "origin": "https://evil.com"}).encode()
    ad_sc6 = hashlib.sha256(rp_id.encode()).digest() + bytes([0x05]) + (6).to_bytes(4, "big")
    sig6 = _sign_assertion(priv, ad_sc6 + hashlib.sha256(cd_evil).digest())
    evil_resp = client.post(
        "/api/v1/admin/passkeys/login/verify",
        headers=headers,
        json={
            "challenge_id": lo2["challenge_id"],
            "id": _b64u(cred_id),
            "client_data_json": _b64u(cd_evil),
            "authenticator_data": _b64u(ad_sc6),
            "signature": _b64u(sig6),
        },
    )
    assert evil_resp.status_code == 401


def test_passkey_firestore_atomic_challenge_consumption_blocks_concurrent_replay() -> None:
    """Verify FirestoreRepository.consume_document enforces precondition delete for challenges."""
    docs: dict[str, dict[str, Any]] = {}

    def handler(request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        if url.endswith(":commit"):
            payload = json.loads(request.content.decode("utf-8"))
            write = payload["writes"][0]
            doc_path = write["delete"].split("/documents/", 1)[1]
            if doc_path not in docs:
                return httpx.Response(404, json={"error": {"status": "NOT_FOUND"}})
            docs.pop(doc_path)
            return httpx.Response(200, json={"writeResults": [{}]})
        doc_path = url.split("/documents/", 1)[1].split("?")[0]
        if request.method == "PATCH":
            payload = json.loads(request.content.decode("utf-8"))
            docs[doc_path] = from_firestore_fields(payload["fields"])
            return httpx.Response(200, json={"fields": to_firestore_fields(docs[doc_path])})
        if request.method == "GET":
            if doc_path not in docs:
                return httpx.Response(404, json={"error": {"status": "NOT_FOUND"}})
            return httpx.Response(200, json={"fields": to_firestore_fields(docs[doc_path])})
        return httpx.Response(405)

    app, headers = _make_app()
    mock_client = httpx.AsyncClient(transport=httpx.MockTransport(handler))
    app.state.firestore_repository._http_client = mock_client
    client = TestClient(app)

    priv = ec.generate_private_key(ec.SECP256R1())
    cred_id = b"firestore-cred-1"
    rp_id = "studio.flm33p.com"
    origin = f"https://{rp_id}"

    opts = client.post(
        "/api/v1/admin/passkeys/register/options",
        headers=headers,
        json={"label": "FS Key"},
    ).json()
    assert f"_admin_passkey_challenges/{opts['challenge_id']}" in docs

    cd = _b64u(
        json.dumps({"type": "webauthn.create", "challenge": opts["challenge"], "origin": origin}).encode()
    )
    att = _build_attestation(rp_id=rp_id, cred_id=cred_id, cose_key=_make_cose_key(priv.public_key()))
    r1 = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={"challenge_id": opts["challenge_id"], "id": _b64u(cred_id), "client_data_json": cd, "attestation_object": _b64u(att)},
    )
    assert r1.status_code == 200
    assert f"_admin_passkey_challenges/{opts['challenge_id']}" not in docs

    # Second use of same challenge fails because document was atomically deleted
    r2 = client.post(
        "/api/v1/admin/passkeys/register/verify",
        headers=headers,
        json={"challenge_id": opts["challenge_id"], "id": _b64u(cred_id), "client_data_json": cd, "attestation_object": _b64u(att)},
    )
    assert r2.status_code == 401


def test_passkey_fail_closed_in_prod_without_domain_or_allowed_emails() -> None:
    """Production runtime without PUBLIC_BASE_DOMAIN or ADMIN_ALLOWED_EMAILS must fail closed."""
    app, headers = _make_app(public_base_domain="", allowed_emails="admin@flm33p.com")
    client = TestClient(app)
    status = client.get("/api/v1/admin/passkeys/status", headers=headers).json()
    assert status["enabled"] is False
    assert client.post("/api/v1/admin/passkeys/login/options", headers=headers).status_code == 403


def test_passkey_proxy_service_account_requires_valid_forwarded_admin_email() -> None:
    """When called via admin_panel SA OIDC, X-Admin-User-Email must be in ADMIN_ALLOWED_EMAILS."""
    settings = Settings(
        environment="production",
        gcp_project_id="proj-passkey-test",
        secret_vault_key="super-secret-vault-key-32-chars!!",
        public_base_domain="flm33p.com",
        admin_allowed_emails="admin@flm33p.com",
        admin_panel_service_account_email="awb-admin-panel-sa@proj.iam.gserviceaccount.com",
        require_oidc_auth=True,
    )
    app = create_app(settings)
    sa_headers = install_fake_oidc_admin(
        app,
        admin_email="awb-admin-panel-sa@proj.iam.gserviceaccount.com",
    )
    client = TestClient(app)

    # Missing X-Admin-User-Email -> 401
    missing = client.post(
        "/api/v1/admin/passkeys/register/options",
        headers=sa_headers,
        json={"label": "Test"},
    )
    assert missing.status_code == 401

    # Unauthorized X-Admin-User-Email -> 401
    unauth = client.post(
        "/api/v1/admin/passkeys/register/options",
        headers={**sa_headers, "X-Admin-User-Email": "attacker@evil.com"},
        json={"label": "Test"},
    )
    assert unauth.status_code == 401

    # Authorized X-Admin-User-Email -> 200
    ok = client.post(
        "/api/v1/admin/passkeys/register/options",
        headers={**sa_headers, "X-Admin-User-Email": "admin@flm33p.com"},
        json={"label": "Test"},
    )
    assert ok.status_code == 200
    assert ok.json()["user_name"] == "admin@flm33p.com"


def test_passkey_proxy_index_and_infra_security_hygiene() -> None:
    """Verify zero manual passkey secrets in proxy/UI and strict cookie/TTL hygiene."""
    server_src = (REPO_ROOT / "admin_panel" / "proxy" / "server.mjs").read_text(encoding="utf-8")
    passkey_src = (REPO_ROOT / "admin_panel" / "proxy" / "passkey.mjs").read_text(encoding="utf-8")
    index_src = (REPO_ROOT / "admin_panel" / "web" / "index.html").read_text(encoding="utf-8")
    firestore_tf = (REPO_ROOT / "infra" / "modules" / "gcp_firestore" / "main.tf").read_text(
        encoding="utf-8"
    )

    for src in (server_src, passkey_src):
        assert "PASSKEY_SESSION_SECRET" not in src
        assert "PASSKEY_CREDENTIALS" not in src
    assert "__Host-awb_session" in passkey_src
    assert "HttpOnly" in passkey_src
    assert "SameSite=Strict" in passkey_src
    assert "x-requested-with" in server_src
    assert "getPublicKey" not in index_src
    assert '"_admin_passkey_challenges"' in firestore_tf
