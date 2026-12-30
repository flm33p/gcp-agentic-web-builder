/**
 * Server-side Cloud Run IAM OIDC helper for Astro SSR & same-origin Data Plane API routes.
 *
 * Mints short-lived Google OIDC ID tokens from the GCP Metadata Server (`roles/run.invoker`)
 * when running on Cloud Run (`GCP_USE_METADATA_AUTH=true` or `K_SERVICE`), with in-memory
 * caching keyed by audience.
 */

interface CachedToken {
  token: string;
  expiresAtMs: number;
}

const tokenCache = new Map<string, CachedToken>();

function decodeJwtExpMs(token: string): number | null {
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  try {
    const normalized = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const padLen = (4 - (normalized.length % 4)) % 4;
    const jsonText = atob(normalized + "=".repeat(padLen));
    const payload = JSON.parse(jsonText) as { exp?: unknown };
    if (typeof payload.exp === "number" && Number.isFinite(payload.exp)) {
      return payload.exp * 1000;
    }
  } catch {
    return null;
  }
  return null;
}

function getRuntimeEnv(
  envOverride?: Record<string, string | undefined>,
): Record<string, string | undefined> {
  if (envOverride) return envOverride;
  return (
    (
      globalThis as {
        process?: { env?: Record<string, string | undefined> };
      }
    ).process?.env ?? {}
  );
}

export function clearOidcTokenCache(): void {
  tokenCache.clear();
}

export function isMetadataOidcEnabled(
  envOverride?: Record<string, string | undefined>,
): boolean {
  const env = getRuntimeEnv(envOverride);
  return env.GCP_USE_METADATA_AUTH === "true" || Boolean(env.K_SERVICE);
}

export function getServerBackendBaseUrl(
  envOverride?: Record<string, string | undefined>,
): string {
  const env = getRuntimeEnv(envOverride);
  const raw =
    env.BACKEND_API_URL ||
    env.PUBLIC_API_BASE_URL ||
    "http://localhost:8080";
  return raw.trim().replace(/\/+$/, "");
}

export async function fetchCloudRunIdToken(
  audience: string,
  options?: {
    envOverride?: Record<string, string | undefined>;
    fetchImpl?: typeof fetch;
    nowMs?: number;
  },
): Promise<string> {
  const cleanAudience = audience.trim().replace(/\/+$/, "");
  if (!cleanAudience) {
    throw new Error("Missing Cloud Run OIDC target audience.");
  }

  const nowMs = options?.nowMs ?? Date.now();
  const cached = tokenCache.get(cleanAudience);
  if (cached && cached.expiresAtMs > nowMs + 60_000) {
    return cached.token;
  }

  const env = getRuntimeEnv(options?.envOverride);
  const metadataBase = (
    env.GCP_METADATA_SERVER_URL || "http://metadata.google.internal"
  )
    .trim()
    .replace(/\/+$/, "");
  const url =
    `${metadataBase}/computeMetadata/v1/instance/service-accounts/default/identity` +
    `?audience=${encodeURIComponent(cleanAudience)}&format=full`;

  const fetchImpl = options?.fetchImpl ?? fetch;
  const resp = await fetchImpl(url, {
    headers: { "Metadata-Flavor": "Google" },
  });
  if (!resp.ok) {
    throw new Error(
      `GCP Metadata Server returned HTTP ${resp.status} for Cloud Run OIDC token.`,
    );
  }
  const token = (await resp.text()).trim();
  if (!token || token.split(".").length !== 3) {
    throw new Error("GCP Metadata Server returned an invalid OIDC JWT.");
  }

  const expMs = decodeJwtExpMs(token) ?? nowMs + 3000 * 1000;
  tokenCache.set(cleanAudience, { token, expiresAtMs: expMs });
  return token;
}

export async function buildBackendAuthHeaders(
  backendBaseUrl: string,
  options?: {
    envOverride?: Record<string, string | undefined>;
    fetchImpl?: typeof fetch;
    nowMs?: number;
  },
): Promise<Record<string, string>> {
  if (!isMetadataOidcEnabled(options?.envOverride)) {
    return {};
  }
  const audience = new URL(backendBaseUrl).origin;
  const token = await fetchCloudRunIdToken(audience, options);
  return { Authorization: `Bearer ${token}` };
}

export function jsonErrorResponse(
  status: number,
  error: string,
  message: string,
): Response {
  return new Response(JSON.stringify({ error, message }), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

export async function proxyDataPlaneRequest(
  upstreamPath: string,
  request: Request,
  options?: {
    envOverride?: Record<string, string | undefined>;
    fetchImpl?: typeof fetch;
  },
): Promise<Response> {
  const backendBaseUrl = getServerBackendBaseUrl(options?.envOverride);
  const incomingUrl = new URL(request.url);
  const cleanPath = upstreamPath.startsWith("/") ? upstreamPath : `/${upstreamPath}`;
  const targetUrl = `${backendBaseUrl}${cleanPath}${incomingUrl.search}`;

  const headers = new Headers();
  const passthroughHeaders = [
    "accept",
    "content-type",
    "user-agent",
    "referer",
    "accept-language",
    "sec-purpose",
    "purpose",
    "x-purpose",
    "x-moz",
    "sec-fetch-site",
    "sec-fetch-mode",
    "sec-fetch-dest",
    "sec-fetch-user",
  ];
  for (const name of passthroughHeaders) {
    const value = request.headers.get(name);
    if (value) headers.set(name, value);
  }

  const env = getRuntimeEnv(options?.envOverride);
  const expectedOriginSecret = (env.ORIGIN_VERIFY_SECRET ?? "").trim();
  const incomingOriginVerify = (request.headers.get("x-awb-origin-verify") ?? "").trim();
  const cfIp = request.headers.get("cf-connecting-ip");
  const cfCountry = request.headers.get("cf-ipcountry");
  if (expectedOriginSecret) {
    if (incomingOriginVerify && incomingOriginVerify === expectedOriginSecret) {
      headers.set("X-AWB-Origin-Verify", incomingOriginVerify);
      if (cfIp) headers.set("CF-Connecting-IP", cfIp);
      if (cfCountry) headers.set("CF-IPCountry", cfCountry);
    }
  } else {
    if (cfIp) headers.set("CF-Connecting-IP", cfIp);
    if (cfCountry) headers.set("CF-IPCountry", cfCountry);
  }
  const forwardedFor = request.headers.get("x-forwarded-for");
  if (forwardedFor) headers.set("X-Forwarded-For", forwardedFor);

  try {
    const authHeaders = await buildBackendAuthHeaders(backendBaseUrl, options);
    for (const [key, val] of Object.entries(authHeaders)) {
      headers.set(key, val);
    }
  } catch (err) {
    return new Response(
      JSON.stringify({
        error: "oidc_auth_unavailable",
        message:
          err instanceof Error ? err.message : "Failed to acquire Cloud Run OIDC token",
      }),
      {
        status: 502,
        headers: {
          "Content-Type": "application/json; charset=utf-8",
          "Cache-Control": "no-store",
        },
      },
    );
  }

  const fetchImpl = options?.fetchImpl ?? fetch;
  const method = request.method.toUpperCase();
  const body =
    method === "GET" || method === "HEAD" ? undefined : await request.arrayBuffer();

  try {
    const upstreamResp = await fetchImpl(targetUrl, {
      method,
      headers,
      body,
      redirect: "manual",
    });

    const respHeaders = new Headers();
    upstreamResp.headers.forEach((value, key) => {
      const lower = key.toLowerCase();
      if (
        lower !== "transfer-encoding" &&
        lower !== "connection" &&
        lower !== "content-encoding" &&
        lower !== "content-length" &&
        !lower.startsWith("access-control-")
      ) {
        respHeaders.set(key, value);
      }
    });

    return new Response(upstreamResp.body, {
      status: upstreamResp.status,
      statusText: upstreamResp.statusText,
      headers: respHeaders,
    });
  } catch (err) {
    return jsonErrorResponse(
      502,
      "backend_unreachable",
      err instanceof Error ? err.message : "Backend request failed",
    );
  }
}
