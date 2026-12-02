import assert from "node:assert/strict";
import { createHash, generateKeyPairSync, sign } from "node:crypto";
import { EventEmitter } from "node:events";
import test from "node:test";

import {
  PASSKEY_AUDIENCE,
  PASSKEY_ISSUER,
  PASSKEY_JWT_TYP,
  PasskeyRateLimiter,
  PasskeyStatusCache,
  RevokedJtiStore,
  SESSION_COOKIE_LOCAL,
  SESSION_COOKIE_SECURE,
  buildClearSessionCookies,
  buildSessionSetCookie,
  extractSessionCookie,
  verifyPasskeySessionToken,
} from "./passkey.mjs";
import { createAdminServerHandler } from "./server.mjs";

const EMAIL = "admin@example.com";
const CID = "a".repeat(32);
const JTI = "b".repeat(32);
const b64u = (buf) => Buffer.from(buf).toString("base64url");

function makeEd25519Keypair() {
  const { publicKey, privateKey } = generateKeyPairSync("ed25519");
  const jwkPub = publicKey.export({ format: "jwk" });
  const kid = b64u(createHash("sha256").update(jwkPub.x).digest().subarray(0, 12));
  const jwk = {
    kty: "OKP",
    crv: "Ed25519",
    alg: "EdDSA",
    use: "sig",
    kid,
    x: jwkPub.x,
  };
  return { privateKey, jwk };
}

function signSessionJwt(privateKey, kid, overrides = {}) {
  const nowSec = Math.floor(Date.now() / 1000);
  const header = b64u(JSON.stringify({ alg: "EdDSA", typ: PASSKEY_JWT_TYP, kid }));
  const payload = b64u(
    JSON.stringify({
      iss: PASSKEY_ISSUER,
      aud: PASSKEY_AUDIENCE,
      email: EMAIL,
      cid: CID,
      jti: JTI,
      iat: nowSec,
      exp: nowSec + 7200,
      ...overrides,
    }),
  );
  const sig = sign(null, Buffer.from(`${header}.${payload}`, "ascii"), privateKey);
  return `${header}.${payload}.${b64u(sig)}`;
}

function makeReq({ method = "GET", url = "/", headers = {}, body = "", encrypted = false } = {}) {
  const req = new EventEmitter();
  req.method = method;
  req.url = url;
  req.headers = headers;
  req.socket = { remoteAddress: "127.0.0.1", encrypted };
  req.destroy = () => {};
  queueMicrotask(() => {
    if (body) req.emit("data", Buffer.from(body));
    req.emit("end");
  });
  return req;
}

function makeRes() {
  const chunks = [];
  let statusCode = 200;
  let headers = {};
  const res = new EventEmitter();
  res.writableEnded = false;
  res.destroyed = false;
  res.writeHead = (code, hdrs) => {
    statusCode = code;
    headers = { ...hdrs };
  };
  res.flushHeaders = () => {};
  res.end = (chunk) => {
    if (chunk) chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
    res.writableEnded = true;
    res.emit("close");
  };
  res.json = () => JSON.parse(Buffer.concat(chunks).toString("utf8"));
  res.status = () => statusCode;
  res.headers = () => headers;
  return res;
}

test("verifyPasskeySessionToken accepts valid Ed25519 JWT and rejects tampering/revocation", async () => {
  const { privateKey, jwk } = makeEd25519Keypair();
  const statusCache = new PasskeyStatusCache({
    backendApiUrl: "https://backend.internal",
    fetchImpl: async () =>
      new Response(
        JSON.stringify({
          enabled: true,
          has_credentials: true,
          rp_id: "studio.example.com",
          jwks: [jwk],
          active_credential_hashes: [CID],
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      ),
  });
  const revoked = new RevokedJtiStore();
  const token = signSessionJwt(privateKey, jwk.kid);

  const claims = await verifyPasskeySessionToken(token, {
    statusCache,
    allowedEmails: [EMAIL],
    revokedJtis: revoked,
  });
  assert.equal(claims.email, EMAIL);

  const [h, p, s] = token.split(".");
  await assert.rejects(
    verifyPasskeySessionToken(`${h}.${p}x.${s}`, {
      statusCache,
      allowedEmails: [EMAIL],
      revokedJtis: revoked,
    }),
  );

  await assert.rejects(
    verifyPasskeySessionToken(token, {
      statusCache,
      allowedEmails: [],
      revokedJtis: revoked,
    }),
  );

  revoked.revoke(JTI, Date.now() + 60_000);
  await assert.rejects(
    verifyPasskeySessionToken(token, {
      statusCache,
      allowedEmails: [EMAIL],
      revokedJtis: revoked,
    }),
    /revoked/,
  );
});

test("cookie helpers enforce __Host- prefix on HTTPS and extract securely", () => {
  const httpsCookie = buildSessionSetCookie("tok123", 7200, true);
  assert.match(httpsCookie, new RegExp(`^${SESSION_COOKIE_SECURE}=tok123;`));
  assert.match(httpsCookie, /HttpOnly; SameSite=Strict; Max-Age=7200; Secure$/);

  const localCookie = buildSessionSetCookie("tok123", 7200, false);
  assert.match(localCookie, new RegExp(`^${SESSION_COOKIE_LOCAL}=tok123;`));
  assert.doesNotMatch(localCookie, /Secure/);

  assert.equal(
    extractSessionCookie({ headers: { cookie: `${SESSION_COOKIE_SECURE}=sec; ${SESSION_COOKIE_LOCAL}=loc` } }),
    "sec",
  );
  assert.equal(buildClearSessionCookies(true).length, 2);
});

test("PasskeyRateLimiter bounds requests per IP", () => {
  const limiter = new PasskeyRateLimiter({ limit: 2, windowMs: 60_000 });
  assert.equal(limiter.allow("1.2.3.4", 1000), true);
  assert.equal(limiter.allow("1.2.3.4", 1001), true);
  assert.equal(limiter.allow("1.2.3.4", 1002), false);
  assert.equal(limiter.allow("5.6.7.8", 1002), true);
});

test("createAdminServerHandler sets HttpOnly cookie on login, enforces CSRF, and strips cookie upstream", async () => {
  const { privateKey, jwk } = makeEd25519Keypair();
  const sessionJwt = signSessionJwt(privateKey, jwk.kid);
  const forwardedCalls = [];

  const handler = createAdminServerHandler({
    panelMode: "private",
    backendApiUrl: "https://backend.internal",
    googleClientId: "client-id.apps.googleusercontent.com",
    allowedEmails: [EMAIL],
    useMetadataAuth: false,
    requireUserGoogleAuth: true,
    fetchImpl: async (url, init = {}) => {
      const u = String(url);
      if (u.endsWith("/api/v1/admin/passkeys/status")) {
        return new Response(
          JSON.stringify({
            enabled: true,
            has_credentials: true,
            rp_id: "studio.example.com",
            jwks: [jwk],
            active_credential_hashes: [CID],
          }),
          { status: 200 },
        );
      }
      if (u.endsWith("/api/v1/admin/passkeys/login/verify")) {
        return new Response(
          JSON.stringify({
            session_token: sessionJwt,
            email: EMAIL,
            expires_in: 7200,
            passkey_id: CID,
          }),
          { status: 200 },
        );
      }
      forwardedCalls.push({ url: u, headers: Object.fromEntries(init.headers.entries()) });
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    },
  });

  // 1. Login verify sets HttpOnly cookie and hides raw JWT from JSON body
  const loginReq = makeReq({
    method: "POST",
    url: "/auth/passkey/login/verify",
    headers: { "x-forwarded-proto": "https" },
    body: JSON.stringify({ challenge_id: "x".repeat(20), id: "cred", client_data_json: "e30", authenticator_data: "a".repeat(37), signature: "sig" }),
  });
  const loginRes = makeRes();
  await handler(loginReq, loginRes);
  assert.equal(loginRes.status(), 200);
  assert.equal(loginRes.json().session_token, undefined);
  assert.equal(loginRes.json().authenticated, true);
  const setCookie = loginRes.headers()["Set-Cookie"];
  assert.match(setCookie, /^__Host-awb_session=/);

  // 2. Mutating /api/* with cookie requires X-Requested-With: awb-studio
  const csrfFailReq = makeReq({
    method: "POST",
    url: "/api/v1/admin/sites/plan",
    headers: { cookie: `${SESSION_COOKIE_SECURE}=${sessionJwt}` },
    body: "{}",
  });
  const csrfFailRes = makeRes();
  await handler(csrfFailReq, csrfFailRes);
  assert.equal(csrfFailRes.status(), 403);

  // 3. Mutating /api/* with cookie + X-Requested-With succeeds and strips cookie upstream
  const apiReq = makeReq({
    method: "POST",
    url: "/api/v1/admin/sites/plan",
    headers: {
      cookie: `${SESSION_COOKIE_SECURE}=${sessionJwt}`,
      "x-requested-with": "awb-studio",
    },
    body: "{}",
  });
  const apiRes = makeRes();
  await handler(apiReq, apiRes);
  assert.equal(apiRes.status(), 200);
  assert.equal(forwardedCalls[0].headers.cookie, undefined);
  assert.equal(forwardedCalls[0].headers["x-admin-user-email"], EMAIL);

  // 4. Logout revokes session
  const logoutReq = makeReq({
    method: "POST",
    url: "/auth/passkey/logout",
    headers: {
      cookie: `${SESSION_COOKIE_SECURE}=${sessionJwt}`,
      "x-requested-with": "awb-studio",
      "x-forwarded-proto": "https",
    },
  });
  const logoutRes = makeRes();
  await handler(logoutReq, logoutRes);
  assert.equal(logoutRes.status(), 200);

  const afterLogoutReq = makeReq({
    method: "GET",
    url: "/api/v1/admin/sites",
    headers: { cookie: `${SESSION_COOKIE_SECURE}=${sessionJwt}` },
  });
  const afterLogoutRes = makeRes();
  await handler(afterLogoutReq, afterLogoutRes);
  assert.equal(afterLogoutRes.status(), 401);
});

test("createAdminServerHandler fails closed on empty allowlist and demo_isolated", async () => {
  const demoHandler = createAdminServerHandler({
    panelMode: "demo_isolated",
    backendApiUrl: "https://backend.internal",
  });
  const demoReq = makeReq({ method: "POST", url: "/auth/passkey/login/options" });
  const demoRes = makeRes();
  await demoHandler(demoReq, demoRes);
  assert.equal(demoRes.status(), 403);

  const emptyAllowlistHandler = createAdminServerHandler({
    panelMode: "private",
    backendApiUrl: "https://backend.internal",
    allowedEmails: [],
    requireUserGoogleAuth: true,
  });
  const emptyReq = makeReq({ method: "POST", url: "/auth/passkey/login/options" });
  const emptyRes = makeRes();
  await emptyAllowlistHandler(emptyReq, emptyRes);
  assert.equal(emptyRes.status(), 403);
});
