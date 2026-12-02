/**
 * Hardened Ed25519 + HttpOnly cookie Passkey verifier for `admin_panel/proxy/server.mjs`.
 *
 * - Zero secrets on the proxy: public Ed25519 JWKs & active credential hashes are fetched
 *   from `awb-backend` over Cloud Run IAM (`GET /api/v1/admin/passkeys/status`).
 * - Sessions use `HttpOnly; SameSite=Strict` cookies (`__Host-awb_session` over HTTPS).
 * - Supports instant revocation via `cid` (backend status cache) and `jti` (logout store).
 */

import { createPublicKey, timingSafeEqual, verify as cryptoVerify } from "node:crypto";

export const PASSKEY_ISSUER = "awb-passkey";
export const PASSKEY_AUDIENCE = "studio";
export const PASSKEY_JWT_TYP = "awb-passkey+jwt";
export const SESSION_COOKIE_SECURE = "__Host-awb_session";
export const SESSION_COOKIE_LOCAL = "awb_session";
export const MAX_PASSKEY_BODY_BYTES = 64 * 1024;
const DEFAULT_STATUS_CACHE_TTL_MS = 30_000;

export function base64UrlDecode(segment) {
  const normalized = String(segment ?? "").replace(/-/g, "+").replace(/_/g, "/");
  const padLen = (4 - (normalized.length % 4)) % 4;
  return Buffer.from(normalized + "=".repeat(padLen), "base64");
}

export function constantTimeEmailMatch(email, allowedList) {
  const target = Buffer.from(String(email ?? "").trim().toLowerCase(), "utf8");
  if (target.length === 0) return false;
  for (const candidate of allowedList) {
    const buf = Buffer.from(String(candidate ?? "").trim().toLowerCase(), "utf8");
    if (buf.length === target.length && timingSafeEqual(buf, target)) {
      return true;
    }
  }
  return false;
}

export class PasskeyStatusCache {
  constructor({
    backendApiUrl = "",
    useMetadataAuth = false,
    metadataProvider = null,
    fetchImpl = fetch,
    ttlMs = DEFAULT_STATUS_CACHE_TTL_MS,
  } = {}) {
    this.backendApiUrl = String(backendApiUrl ?? "").trim().replace(/\/+$/, "");
    this.useMetadataAuth = Boolean(useMetadataAuth);
    this.metadataProvider = metadataProvider;
    this.fetchImpl = fetchImpl;
    this.ttlMs = ttlMs;
    this.keys = new Map();
    this.activeHashes = new Set();
    this.cachedStatus = null;
    this.expiresAtMs = 0;
  }

  invalidate() {
    this.expiresAtMs = 0;
  }

  async getStatus(nowMs = Date.now(), { forceRefresh = false } = {}) {
    if (!forceRefresh && this.cachedStatus && this.expiresAtMs > nowMs) {
      return this.cachedStatus;
    }
    if (!this.backendApiUrl) {
      return {
        enabled: false,
        has_credentials: false,
        rp_id: "",
        jwks: [],
        active_credential_hashes: [],
      };
    }

    const headers = { Accept: "application/json" };
    if (this.useMetadataAuth && this.metadataProvider) {
      const backendOrigin = new URL(this.backendApiUrl).origin;
      const iamToken = await this.metadataProvider.getIdToken(backendOrigin, nowMs);
      headers.Authorization = `Bearer ${iamToken}`;
    }

    const resp = await this.fetchImpl(`${this.backendApiUrl}/api/v1/admin/passkeys/status`, {
      method: "GET",
      headers,
    });
    if (!resp.ok) {
      throw new Error(`Passkey status fetch failed with HTTP ${resp.status}`);
    }
    const payload = await resp.json();

    const nextKeys = new Map();
    for (const jwk of payload.jwks ?? []) {
      if (
        jwk &&
        jwk.kty === "OKP" &&
        jwk.crv === "Ed25519" &&
        typeof jwk.kid === "string" &&
        jwk.kid &&
        typeof jwk.x === "string" &&
        jwk.x
      ) {
        nextKeys.set(jwk.kid, createPublicKey({ key: jwk, format: "jwk" }));
      }
    }

    this.keys = nextKeys;
    this.activeHashes = new Set(
      Array.isArray(payload.active_credential_hashes)
        ? payload.active_credential_hashes.map((v) => String(v))
        : [],
    );
    this.cachedStatus = payload;
    this.expiresAtMs = nowMs + this.ttlMs;
    return payload;
  }

  async getKey(kid, nowMs = Date.now()) {
    if (this.keys.has(kid) && this.expiresAtMs > nowMs) {
      return this.keys.get(kid);
    }
    await this.getStatus(nowMs, { forceRefresh: true });
    return this.keys.get(kid) ?? null;
  }

  async isCredentialActive(cid, nowMs = Date.now()) {
    await this.getStatus(nowMs);
    return this.activeHashes.has(String(cid ?? ""));
  }
}

export class PasskeyRateLimiter {
  constructor({ limit = 20, windowMs = 60_000, maxKeys = 1024 } = {}) {
    this.limit = limit;
    this.windowMs = windowMs;
    this.maxKeys = maxKeys;
    this.hits = new Map();
  }

  allow(ip, nowMs = Date.now()) {
    const key = String(ip ?? "unknown").trim() || "unknown";
    const cutoff = nowMs - this.windowMs;
    const prev = this.hits.get(key) ?? [];
    const recent = prev.filter((ts) => ts > cutoff);
    if (recent.length >= this.limit) {
      this.hits.set(key, recent);
      return false;
    }
    if (!this.hits.has(key) && this.hits.size >= this.maxKeys) {
      const oldestKey = this.hits.keys().next().value;
      if (oldestKey !== undefined) this.hits.delete(oldestKey);
    }
    recent.push(nowMs);
    this.hits.set(key, recent);
    return true;
  }
}

export class RevokedJtiStore {
  constructor(maxEntries = 2048) {
    this.maxEntries = maxEntries;
    this.revoked = new Map();
  }

  revoke(jti, expMs, nowMs = Date.now()) {
    if (!jti || typeof jti !== "string") return;
    for (const [k, exp] of this.revoked) {
      if (exp <= nowMs) this.revoked.delete(k);
    }
    if (this.revoked.size >= this.maxEntries && !this.revoked.has(jti)) {
      const oldest = this.revoked.keys().next().value;
      if (oldest !== undefined) this.revoked.delete(oldest);
    }
    this.revoked.set(jti, expMs);
  }

  isRevoked(jti, nowMs = Date.now()) {
    const exp = this.revoked.get(jti);
    if (exp === undefined) return false;
    if (exp <= nowMs) {
      this.revoked.delete(jti);
      return false;
    }
    return true;
  }
}

export async function verifyPasskeySessionToken(
  token,
  { statusCache, allowedEmails = [], revokedJtis = null, nowMs = Date.now() } = {},
) {
  if (!token || typeof token !== "string") {
    throw new Error("Missing passkey session token");
  }
  const parts = token.trim().split(".");
  if (parts.length !== 3) {
    throw new Error("Malformed passkey session token");
  }
  const [headerB64, payloadB64, sigB64] = parts;

  let header;
  let claims;
  let signature;
  try {
    header = JSON.parse(base64UrlDecode(headerB64).toString("utf8"));
    claims = JSON.parse(base64UrlDecode(payloadB64).toString("utf8"));
    signature = base64UrlDecode(sigB64);
  } catch {
    throw new Error("Unparseable passkey session token");
  }

  if (
    header?.alg !== "EdDSA" ||
    header?.typ !== PASSKEY_JWT_TYP ||
    typeof header?.kid !== "string" ||
    !header.kid
  ) {
    throw new Error("Unsupported passkey session token header");
  }

  if (!statusCache) {
    throw new Error("Passkey status verifier is unavailable");
  }
  const publicKey = await statusCache.getKey(header.kid, nowMs);
  if (!publicKey) {
    throw new Error("Unknown passkey session key ID");
  }

  const signingInput = Buffer.from(`${headerB64}.${payloadB64}`, "ascii");
  const validSig = cryptoVerify(null, signingInput, publicKey, signature);
  if (!validSig) {
    throw new Error("Invalid passkey session signature");
  }

  const nowSec = nowMs / 1000;
  if (claims?.iss !== PASSKEY_ISSUER || claims?.aud !== PASSKEY_AUDIENCE) {
    throw new Error("Invalid passkey session issuer or audience");
  }
  if (typeof claims?.exp !== "number" || claims.exp <= nowSec - 30) {
    throw new Error("Expired passkey session");
  }
  if (typeof claims?.iat !== "number" || claims.iat > nowSec + 30) {
    throw new Error("Passkey session issued in the future");
  }
  if (typeof claims?.jti !== "string" || claims.jti.length < 16) {
    throw new Error("Missing passkey session jti");
  }
  if (revokedJtis?.isRevoked(claims.jti, nowMs)) {
    throw new Error("Passkey session has been revoked");
  }
  if (typeof claims?.cid !== "string" || claims.cid.length < 16) {
    throw new Error("Missing passkey credential hash");
  }
  if (!(await statusCache.isCredentialActive(claims.cid, nowMs))) {
    throw new Error("Passkey credential is no longer active");
  }

  const email = String(claims?.email ?? "").trim().toLowerCase();
  if (!email || allowedEmails.length === 0 || !constantTimeEmailMatch(email, allowedEmails)) {
    throw new Error("Email is not authorized for Control Plane access");
  }

  return claims;
}

export function extractSessionCookie(req) {
  const cookieHeader = req?.headers?.cookie;
  if (typeof cookieHeader !== "string" || !cookieHeader) return "";
  const found = new Map();
  for (const part of cookieHeader.split(";")) {
    const idx = part.indexOf("=");
    if (idx === -1) continue;
    const name = part.slice(0, idx).trim();
    const val = part.slice(idx + 1).trim();
    if (name && val) found.set(name, val);
  }
  return found.get(SESSION_COOKIE_SECURE) ?? found.get(SESSION_COOKIE_LOCAL) ?? "";
}

export function buildSessionSetCookie(token, maxAgeSec, isSecure) {
  const name = isSecure ? SESSION_COOKIE_SECURE : SESSION_COOKIE_LOCAL;
  const maxAge = Math.max(0, Math.floor(Number(maxAgeSec) || 7200));
  return `${name}=${token}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${maxAge}${isSecure ? "; Secure" : ""}`;
}

export function buildClearSessionCookies(isSecure) {
  const cookies = [`${SESSION_COOKIE_LOCAL}=; Path=/; HttpOnly; SameSite=Strict; Max-Age=0`];
  if (isSecure) {
    cookies.push(
      `${SESSION_COOKIE_SECURE}=; Path=/; HttpOnly; SameSite=Strict; Max-Age=0; Secure`,
    );
  }
  return cookies;
}
