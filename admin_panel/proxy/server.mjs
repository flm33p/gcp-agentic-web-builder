/**
 * Same-origin OIDC proxy + Flutter Web static SPA server for `studio.` (Cloud Run $0/mes).
 *
 * Security model:
 * - Zero static bearer tokens.
 * - Verifies incoming user Google ID Tokens (RS256 via Google JWKS + ADMIN_ALLOWED_EMAILS).
 * - Mints short-lived Cloud Run IAM OIDC tokens from GCP Metadata Server (`roles/run.invoker`)
 *   to call the private `awb-backend` service.
 * - Blocks `/api/*` completely when `PANEL_MODE=demo_isolated`.
 */

import { createPublicKey, timingSafeEqual, verify as cryptoVerify } from "node:crypto";
import { createReadStream, existsSync, statSync } from "node:fs";
import http from "node:http";
import path from "node:path";
import { Readable } from "node:stream";
import { fileURLToPath } from "node:url";

const DEFAULT_CERTS_URL = "https://www.googleapis.com/oauth2/v3/certs";
const DEFAULT_METADATA_URL = "http://metadata.google.internal";
const ALLOWED_ISSUERS = new Set(["https://accounts.google.com", "accounts.google.com"]);

const SECURITY_HEADERS = {
  "X-Content-Type-Options": "nosniff",
  "X-Frame-Options": "DENY",
  "Referrer-Policy": "strict-origin-when-cross-origin",
  "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
  "Cross-Origin-Opener-Policy": "same-origin-allow-popups",
};

const NO_CACHE_ENTRYPOINTS = new Set([
  "/",
  "/index.html",
  "/flutter_bootstrap.js",
  "/flutter.js",
  "/flutter_service_worker.js",
  "/version.json",
  "/manifest.json",
]);

const IMMUTABLE_EXTS = new Set([
  ".js",
  ".css",
  ".wasm",
  ".png",
  ".jpg",
  ".jpeg",
  ".gif",
  ".webp",
  ".svg",
  ".ico",
  ".woff",
  ".woff2",
]);

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".gif": "image/gif",
  ".webp": "image/webp",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
  ".txt": "text/plain; charset=utf-8",
};

function base64UrlDecode(segment) {
  const normalized = segment.replace(/-/g, "+").replace(/_/g, "/");
  const padLen = (4 - (normalized.length % 4)) % 4;
  return Buffer.from(normalized + "=".repeat(padLen), "base64");
}

function constantTimeEmailMatch(email, allowedList) {
  const target = Buffer.from(email.trim().toLowerCase(), "utf8");
  for (const candidate of allowedList) {
    const buf = Buffer.from(candidate.trim().toLowerCase(), "utf8");
    if (buf.length === target.length && timingSafeEqual(buf, target)) {
      return true;
    }
  }
  return false;
}

export class JwksCache {
  constructor(certsUrl = DEFAULT_CERTS_URL, fetchImpl = fetch) {
    this.certsUrl = certsUrl;
    this.fetchImpl = fetchImpl;
    this.keys = new Map();
    this.expiresAtMs = 0;
  }

  async getKey(kid, nowMs = Date.now()) {
    if (this.keys.has(kid) && this.expiresAtMs > nowMs) {
      return this.keys.get(kid);
    }
    await this.refresh(nowMs);
    return this.keys.get(kid) ?? null;
  }

  async refresh(nowMs = Date.now()) {
    const resp = await this.fetchImpl(this.certsUrl, {
      headers: { Accept: "application/json" },
    });
    if (!resp.ok) {
      throw new Error(`Google JWKS fetch failed with HTTP ${resp.status}`);
    }
    const payload = await resp.json();
    const nextKeys = new Map();
    for (const jwk of payload.keys ?? []) {
      if (jwk && jwk.kty === "RSA" && typeof jwk.kid === "string" && jwk.n && jwk.e) {
        nextKeys.set(jwk.kid, createPublicKey({ key: jwk, format: "jwk" }));
      }
    }
    if (nextKeys.size === 0) {
      throw new Error("Google JWKS response contained no RSA keys");
    }
    this.keys = nextKeys;
    this.expiresAtMs = nowMs + 3600 * 1000;
  }
}

export async function verifyGoogleIdToken(
  token,
  {
    jwksCache,
    allowedEmails = [],
    expectedClientId = "",
    requireClientId = false,
    nowMs = Date.now(),
  } = {},
) {
  if (!token || typeof token !== "string") {
    throw new Error("Missing Google ID token");
  }
  const parts = token.trim().split(".");
  if (parts.length !== 3) {
    throw new Error("Malformed Google ID token");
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
    throw new Error("Unparseable Google ID token");
  }

  if (header?.alg !== "RS256" || typeof header?.kid !== "string" || !header.kid) {
    throw new Error("Unsupported Google ID token algorithm");
  }

  const cache = jwksCache ?? new JwksCache();
  let publicKey = await cache.getKey(header.kid, nowMs);
  if (!publicKey) {
    await cache.refresh(nowMs);
    publicKey = await cache.getKey(header.kid, nowMs);
  }
  if (!publicKey) {
    throw new Error("Unknown Google ID token key ID");
  }

  const signingInput = Buffer.from(`${headerB64}.${payloadB64}`, "ascii");
  const validSig = cryptoVerify("RSA-SHA256", signingInput, publicKey, signature);
  if (!validSig) {
    throw new Error("Invalid Google ID token signature");
  }

  const nowSec = nowMs / 1000;
  if (!ALLOWED_ISSUERS.has(String(claims?.iss ?? "").trim())) {
    throw new Error("Invalid Google ID token issuer");
  }
  if (typeof claims?.exp !== "number" || claims.exp <= nowSec - 30) {
    throw new Error("Expired Google ID token");
  }
  if (typeof claims?.iat === "number" && claims.iat > nowSec + 30) {
    throw new Error("Google ID token issued in the future");
  }

  const emailVerified =
    claims?.email_verified === true ||
    String(claims?.email_verified ?? "").toLowerCase() === "true";
  const email = String(claims?.email ?? "").trim().toLowerCase();
  if (!emailVerified || !email) {
    throw new Error("Google ID token email is missing or unverified");
  }

  if (requireClientId && !expectedClientId.trim()) {
    throw new Error("GOOGLE_OAUTH_CLIENT_ID must be configured in production");
  }
  if (expectedClientId.trim()) {
    const aud = String(claims?.aud ?? "").trim();
    if (aud !== expectedClientId.trim()) {
      throw new Error("Google ID token audience mismatch");
    }
  }

  if (allowedEmails.length > 0 && !constantTimeEmailMatch(email, allowedEmails)) {
    throw new Error("Email is not authorized for Control Plane access");
  }

  return claims;
}

function extractCloudflareAccessJwt(req) {
  const headerToken = req.headers["cf-access-jwt-assertion"];
  if (typeof headerToken === "string" && headerToken.trim()) {
    return headerToken.trim();
  }
  const cookieHeader = req.headers.cookie;
  if (typeof cookieHeader === "string" && cookieHeader) {
    for (const part of cookieHeader.split(";")) {
      const idx = part.indexOf("=");
      if (idx === -1) continue;
      const name = part.slice(0, idx).trim();
      if (name === "CF_Authorization") {
        const val = part.slice(idx + 1).trim();
        if (val) return val;
      }
    }
  }
  return "";
}

export async function verifyCloudflareAccessJwt(
  token,
  {
    jwksCache,
    expectedAud = "",
    teamDomain = "",
    nowMs = Date.now(),
  } = {},
) {
  const cleanAud = String(expectedAud ?? "").trim();
  const cleanTeam = String(teamDomain ?? "")
    .trim()
    .replace(/^https?:\/\//i, "")
    .replace(/\/+$/, "");
  if (!cleanAud || !cleanTeam) {
    throw new Error("Cloudflare Access audience/team domain is not configured");
  }
  if (!token || typeof token !== "string") {
    throw new Error("Missing Cloudflare Access JWT");
  }
  const parts = token.trim().split(".");
  if (parts.length !== 3) {
    throw new Error("Malformed Cloudflare Access JWT");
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
    throw new Error("Unparseable Cloudflare Access JWT");
  }

  if (header?.alg !== "RS256" || typeof header?.kid !== "string" || !header.kid) {
    throw new Error("Unsupported Cloudflare Access JWT algorithm");
  }

  const certsUrl = `https://${cleanTeam}/cdn-cgi/access/certs`;
  const cache = jwksCache ?? new JwksCache(certsUrl);
  let publicKey = await cache.getKey(header.kid, nowMs);
  if (!publicKey) {
    await cache.refresh(nowMs);
    publicKey = await cache.getKey(header.kid, nowMs);
  }
  if (!publicKey) {
    throw new Error("Unknown Cloudflare Access JWT key ID");
  }

  const signingInput = Buffer.from(`${headerB64}.${payloadB64}`, "ascii");
  const validSig = cryptoVerify("RSA-SHA256", signingInput, publicKey, signature);
  if (!validSig) {
    throw new Error("Invalid Cloudflare Access JWT signature");
  }

  const nowSec = nowMs / 1000;
  const expectedIssuer = `https://${cleanTeam}`;
  const iss = String(claims?.iss ?? "").trim().replace(/\/+$/, "");
  if (iss !== expectedIssuer) {
    throw new Error("Invalid Cloudflare Access JWT issuer");
  }
  if (typeof claims?.exp !== "number" || claims.exp <= nowSec - 30) {
    throw new Error("Expired Cloudflare Access JWT");
  }
  if (typeof claims?.iat === "number" && claims.iat > nowSec + 30) {
    throw new Error("Cloudflare Access JWT issued in the future");
  }

  const rawAud = claims?.aud;
  const audList = Array.isArray(rawAud)
    ? rawAud.map((v) => String(v ?? "").trim())
    : [String(rawAud ?? "").trim()];
  if (!audList.includes(cleanAud)) {
    throw new Error("Cloudflare Access JWT audience mismatch");
  }

  return claims;
}

export class MetadataOidcTokenProvider {
  constructor(metadataServerUrl = DEFAULT_METADATA_URL, fetchImpl = fetch) {
    this.metadataServerUrl = metadataServerUrl.replace(/\/+$/, "");
    this.fetchImpl = fetchImpl;
    this.cache = new Map();
  }

  async getIdToken(audience, nowMs = Date.now()) {
    const cleanAud = audience.trim().replace(/\/+$/, "");
    const existing = this.cache.get(cleanAud);
    if (existing && existing.expiresAtMs > nowMs + 60_000) {
      return existing.token;
    }

    const url =
      `${this.metadataServerUrl}/computeMetadata/v1/instance/service-accounts/default/identity` +
      `?audience=${encodeURIComponent(cleanAud)}&format=full`;
    const resp = await this.fetchImpl(url, {
      headers: { "Metadata-Flavor": "Google" },
    });
    if (!resp.ok) {
      throw new Error(`Metadata Server OIDC request failed with HTTP ${resp.status}`);
    }
    const token = (await resp.text()).trim();
    if (!token || token.split(".").length !== 3) {
      throw new Error("Metadata Server returned an invalid OIDC token");
    }

    let expiresAtMs = nowMs + 3000 * 1000;
    try {
      const payload = JSON.parse(base64UrlDecode(token.split(".")[1]).toString("utf8"));
      if (typeof payload.exp === "number") {
        expiresAtMs = payload.exp * 1000;
      }
    } catch {
      // Fallback to 50m cache if payload decoding fails
    }

    this.cache.set(cleanAud, { token, expiresAtMs });
    return token;
  }
}

function sendJson(res, statusCode, body, extraHeaders = {}) {
  res.writeHead(statusCode, {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    ...SECURITY_HEADERS,
    ...extraHeaders,
  });
  res.end(JSON.stringify(body));
}

function resolveCacheControl(pathname) {
  if (
    NO_CACHE_ENTRYPOINTS.has(pathname) ||
    /^\/main\.dart\.(?:js|mjs|wasm)$/i.test(pathname)
  ) {
    return "no-cache, must-revalidate, max-age=0";
  }
  const ext = path.extname(pathname).toLowerCase();
  if (IMMUTABLE_EXTS.has(ext)) {
    return "public, max-age=604800, immutable";
  }
  return "no-cache";
}

function readRequestBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on("data", (chunk) => chunks.push(chunk));
    req.on("end", () => resolve(Buffer.concat(chunks)));
    req.on("error", reject);
  });
}

export function createAdminServerHandler(options = {}) {
  const panelMode = (options.panelMode ?? process.env.PANEL_MODE ?? "private")
    .trim()
    .toLowerCase();
  const backendApiUrl = (options.backendApiUrl ?? process.env.BACKEND_API_URL ?? "")
    .trim()
    .replace(/\/+$/, "");
  const staticDir = path.resolve(
    options.staticDir ?? process.env.STATIC_DIR ?? "/usr/share/awb/html",
  );
  const googleClientId = (
    options.googleClientId ??
    process.env.GOOGLE_OAUTH_CLIENT_ID ??
    ""
  ).trim();
  const allowedEmails = (
    options.allowedEmails ??
    (process.env.ADMIN_ALLOWED_EMAILS ?? "")
      .split(/[,;\s]+/)
      .map((s) => s.trim().toLowerCase())
      .filter(Boolean)
  );
  const useMetadataAuth =
    options.useMetadataAuth ??
    (process.env.GCP_USE_METADATA_AUTH === "true" || Boolean(process.env.K_SERVICE));
  const requireUserGoogleAuth =
    options.requireUserGoogleAuth ??
    (allowedEmails.length > 0 || Boolean(googleClientId) || Boolean(process.env.K_SERVICE));
  const requireClientId =
    options.requireClientId ??
    (Boolean(process.env.K_SERVICE) ||
      process.env.NODE_ENV === "production" ||
      Boolean(googleClientId));
  const cfAccessAud = (options.cfAccessAud ?? process.env.CF_ACCESS_AUD ?? "").trim();
  const cfAccessTeamDomain = (
    options.cfAccessTeamDomain ??
    process.env.CF_ACCESS_TEAM_DOMAIN ??
    ""
  )
    .trim()
    .replace(/^https?:\/\//i, "")
    .replace(/\/+$/, "");
  const cfAccessRequested =
    options.enableCloudflareAccessCheck ??
    (process.env.ENABLE_CLOUDFLARE_ACCESS_CHECK === "true" ||
      Boolean(cfAccessAud && cfAccessTeamDomain));
  const fetchImpl = options.fetchImpl ?? fetch;
  const jwksCache =
    options.jwksCache ??
    new JwksCache(
      options.googleCertsUrl ?? process.env.GOOGLE_OIDC_CERTS_URL ?? DEFAULT_CERTS_URL,
      fetchImpl,
    );
  const cfAccessJwksCache =
    options.cfAccessJwksCache ??
    (cfAccessTeamDomain
      ? new JwksCache(`https://${cfAccessTeamDomain}/cdn-cgi/access/certs`, fetchImpl)
      : null);
  const metadataProvider =
    options.metadataProvider ??
    new MetadataOidcTokenProvider(
      options.metadataServerUrl ??
        process.env.GCP_METADATA_SERVER_URL ??
        DEFAULT_METADATA_URL,
      fetchImpl,
    );

  return async function handleRequest(req, res) {
    const reqUrl = new URL(req.url ?? "/", "http://localhost");
    const pathname = reqUrl.pathname;

    if (pathname === "/healthz") {
      res.writeHead(200, {
        "Content-Type": "text/plain; charset=utf-8",
        "Cache-Control": "no-store",
        ...SECURITY_HEADERS,
      });
      res.end("ok\n");
      return;
    }

    if (cfAccessRequested) {
      if (!cfAccessAud || !cfAccessTeamDomain || !cfAccessJwksCache) {
        sendJson(res, 503, {
          error: "cloudflare_access_misconfigured",
          message: "CF_ACCESS_AUD and CF_ACCESS_TEAM_DOMAIN must be configured.",
        });
        return;
      }
      try {
        await verifyCloudflareAccessJwt(extractCloudflareAccessJwt(req), {
          jwksCache: cfAccessJwksCache,
          expectedAud: cfAccessAud,
          teamDomain: cfAccessTeamDomain,
        });
      } catch (err) {
        sendJson(res, 403, {
          error: "cloudflare_access_required",
          message:
            err instanceof Error
              ? err.message
              : "Valid Cloudflare Access assertion required",
        });
        return;
      }
    }

    if (pathname === "/auth/config") {
      sendJson(res, 200, {
        panel_mode: panelMode,
        google_oauth_client_id: googleClientId,
        same_origin_proxy: true,
        oidc_required: requireUserGoogleAuth,
      });
      return;
    }

    if (pathname.startsWith("/api/") || pathname === "/health") {
      if (panelMode === "demo_isolated") {
        sendJson(res, 403, {
          error: "demo_isolated",
          message: "Demo Admin Panel is network-isolated from the Control Plane backend.",
        });
        return;
      }

      if (!backendApiUrl) {
        sendJson(res, 502, {
          error: "backend_not_configured",
          message: "BACKEND_API_URL is not configured on admin_panel proxy.",
        });
        return;
      }

      let verifiedEmail = "";
      const rawAuth = req.headers.authorization;
      const altToken = req.headers["x-admin-id-token"];
      const userIdToken =
        typeof altToken === "string" && altToken.trim()
          ? altToken.trim()
          : typeof rawAuth === "string" && rawAuth.toLowerCase().startsWith("bearer ")
            ? rawAuth.slice(7).trim()
            : "";

      if ((pathname.startsWith("/api/") || pathname === "/health") && requireUserGoogleAuth) {
        if (allowedEmails.length === 0) {
          sendJson(res, 403, {
            error: "admin_allowlist_empty",
            message: "ADMIN_ALLOWED_EMAILS must be configured in production.",
          });
          return;
        }
        try {
          const claims = await verifyGoogleIdToken(userIdToken, {
            jwksCache,
            allowedEmails,
            expectedClientId: googleClientId,
            requireClientId,
          });
          verifiedEmail = String(claims.email ?? "");
        } catch (err) {
          sendJson(
            res,
            401,
            {
              error: "unauthorized_admin",
              message: err instanceof Error ? err.message : "Unauthorized Google ID token",
            },
            { "WWW-Authenticate": "Bearer" },
          );
          return;
        }
      }

      const upstreamHeaders = new Headers();
      for (const [k, v] of Object.entries(req.headers)) {
        const lower = k.toLowerCase();
        if (
          lower === "host" ||
          lower === "connection" ||
          lower === "content-length" ||
          lower === "authorization" ||
          lower === "x-admin-id-token"
        ) {
          continue;
        }
        if (typeof v === "string") {
          upstreamHeaders.set(k, v);
        } else if (Array.isArray(v)) {
          upstreamHeaders.set(k, v.join(", "));
        }
      }

      if (verifiedEmail) {
        upstreamHeaders.set("X-Admin-User-Email", verifiedEmail);
      }

      if (useMetadataAuth) {
        try {
          const backendOrigin = new URL(backendApiUrl).origin;
          const iamOidcToken = await metadataProvider.getIdToken(backendOrigin);
          upstreamHeaders.set("Authorization", `Bearer ${iamOidcToken}`);
        } catch (err) {
          sendJson(res, 502, {
            error: "oidc_mint_failed",
            message:
              err instanceof Error ? err.message : "Failed to mint Cloud Run OIDC token",
          });
          return;
        }
      }

      const method = (req.method ?? "GET").toUpperCase();
      const body =
        method === "GET" || method === "HEAD" ? undefined : await readRequestBody(req);

      const upstreamAbort = new AbortController();
      const abortUpstream = () => {
        if (!res.writableEnded && !upstreamAbort.signal.aborted) {
          upstreamAbort.abort();
        }
      };
      req.on("aborted", abortUpstream);
      res.on("close", () => {
        if (!res.writableEnded) {
          abortUpstream();
        }
      });

      try {
        const targetUrl = `${backendApiUrl}${pathname}${reqUrl.search}`;
        const upstreamResp = await fetchImpl(targetUrl, {
          method,
          headers: upstreamHeaders,
          body,
          redirect: "manual",
          signal: upstreamAbort.signal,
        });

        const respHeaders = { ...SECURITY_HEADERS };
        upstreamResp.headers.forEach((value, key) => {
          const lower = key.toLowerCase();
          if (
            lower !== "transfer-encoding" &&
            lower !== "connection" &&
            lower !== "cache-control"
          ) {
            respHeaders[key] = value;
          }
        });
        const respContentType = String(
          upstreamResp.headers.get("content-type") ?? "",
        ).toLowerCase();
        if (respContentType.includes("text/event-stream") && upstreamResp.body) {
          delete respHeaders["content-length"];
          delete respHeaders["Content-Length"];
          respHeaders["Cache-Control"] = "no-cache, no-transform";
          respHeaders["X-Accel-Buffering"] = "no";
          res.writeHead(upstreamResp.status, respHeaders);
          res.flushHeaders?.();
          const sseStream = Readable.fromWeb(upstreamResp.body);
          res.on("close", () => {
            if (!res.writableEnded) {
              abortUpstream();
              sseStream.destroy();
            }
          });
          sseStream.on("error", () => {
            if (!res.writableEnded) {
              res.end();
            }
          });
          sseStream.pipe(res);
          return;
        }
        respHeaders["Cache-Control"] = "no-store";
        const buf = Buffer.from(await upstreamResp.arrayBuffer());
        res.writeHead(upstreamResp.status, respHeaders);
        res.end(buf);
      } catch (err) {
        if (upstreamAbort.signal.aborted || res.writableEnded || res.destroyed) {
          return;
        }
        sendJson(res, 502, {
          error: "upstream_unreachable",
          message: err instanceof Error ? err.message : "Upstream request failed",
        });
      }
      return;
    }

    // Serve Flutter Web SPA static files safely
    let relPath = decodeURIComponent(pathname);
    if (relPath === "/") {
      relPath = "/index.html";
    }
    let filePath = path.resolve(staticDir, `.${relPath}`);
    if (!filePath.startsWith(staticDir)) {
      res.writeHead(403, SECURITY_HEADERS);
      res.end("Forbidden");
      return;
    }

    if (!existsSync(filePath) || statSync(filePath).isDirectory()) {
      const ext = path.extname(relPath);
      if (ext) {
        res.writeHead(404, SECURITY_HEADERS);
        res.end("Not Found");
        return;
      }
      filePath = path.join(staticDir, "index.html");
      if (!existsSync(filePath)) {
        res.writeHead(404, SECURITY_HEADERS);
        res.end("Not Found");
        return;
      }
    }

    const servedExt = path.extname(filePath).toLowerCase();
    const contentType = MIME_TYPES[servedExt] ?? "application/octet-stream";
    res.writeHead(200, {
      "Content-Type": contentType,
      "Cache-Control": resolveCacheControl(pathname),
      ...SECURITY_HEADERS,
    });
    createReadStream(filePath).pipe(res);
  };
}

const isEntrypoint =
  process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);

if (isEntrypoint) {
  const port = Number.parseInt(process.env.PORT ?? "8080", 10);
  const server = http.createServer(createAdminServerHandler());
  server.listen(port, "0.0.0.0", () => {
    console.log(`Admin OIDC proxy listening on 0.0.0.0:${port}`);
  });
}
