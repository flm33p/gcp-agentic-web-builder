import { jsonErrorResponse, proxyDataPlaneRequest } from "./gcp-oidc.ts";

export const MAX_SAME_ORIGIN_MEDIA_BYTES = 5 * 1024 * 1024;
const MEDIA_FETCH_TIMEOUT_MS = 15_000;
const SAFE_ASSET_ID_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/;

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

export function isValidMediaParam(value: string): boolean {
  const clean = value.trim();
  if (!clean || clean.includes("..") || clean.includes("/") || clean.includes("\\")) {
    return false;
  }
  return SAFE_ASSET_ID_RE.test(clean);
}

function readSafeEnvVar(
  env: Record<string, string | undefined>,
  key: string,
): string | undefined {
  try {
    return env[key];
  } catch {
    return undefined;
  }
}

export function isAllowedMediaRedirectTarget(
  locationUrl: string,
  envOverride?: Record<string, string | undefined>,
): boolean {
  let parsed: URL;
  try {
    parsed = new URL(locationUrl);
  } catch {
    return false;
  }
  if (parsed.protocol === "https:" && parsed.hostname === "storage.googleapis.com") {
    return true;
  }

  const env = getRuntimeEnv(envOverride);
  const extraOrigins = [
    readSafeEnvVar(env, "GCS_PUBLIC_CDN_BASE_URL"),
    readSafeEnvVar(env, "GCS_EMULATOR_HOST"),
  ]
    .map((v) => (v ?? "").trim())
    .filter(Boolean);

  for (const rawOrigin of extraOrigins) {
    try {
      const normalized =
        rawOrigin.startsWith("http://") || rawOrigin.startsWith("https://")
          ? rawOrigin
          : `http://${rawOrigin}`;
      const allowed = new URL(normalized);
      if (parsed.origin === allowed.origin) {
        return true;
      }
    } catch {
      // Ignore malformed env origin
    }
  }
  return false;
}

export function shouldStreamMediaSameOrigin(
  mimeType: string,
  disposition: string,
): boolean {
  const mime = mimeType.trim().toLowerCase();
  const disp = disposition.trim().toLowerCase();
  if (mime.startsWith("video/") || mime.startsWith("audio/")) {
    return false;
  }
  return (
    mime === "application/pdf" ||
    disp === "attachment" ||
    mime.startsWith("image/")
  );
}

export function sanitizeHeaderFilename(
  rawFilename: string,
  fallbackMime: string,
): string {
  const base = rawFilename.trim().replace(/\\/g, "/").split("/").pop() ?? "";
  const cleaned = base
    .replace(/[^A-Za-z0-9._-]+/g, "_")
    .replace(/^[._-]+|[._-]+$/g, "");
  if (cleaned) {
    return cleaned.slice(0, 180);
  }
  return fallbackMime.toLowerCase() === "application/pdf"
    ? "document.pdf"
    : "asset.bin";
}

export async function proxyMediaAssetRequest(
  siteIdParam: string | undefined,
  assetIdParam: string | undefined,
  request: Request,
  options?: {
    envOverride?: Record<string, string | undefined>;
    fetchImpl?: typeof fetch;
    maxProxyBytes?: number;
    proxyImpl?: typeof proxyDataPlaneRequest;
  },
): Promise<Response> {
  const rawSiteId = siteIdParam?.trim() ?? "";
  const rawAssetId = assetIdParam?.trim() ?? "";
  if (!rawSiteId || !rawAssetId) {
    return jsonErrorResponse(
      400,
      "missing_parameters",
      "Both site_id and asset_id are required.",
    );
  }
  if (!isValidMediaParam(rawSiteId) || !isValidMediaParam(rawAssetId)) {
    return jsonErrorResponse(
      404,
      "resource_not_found",
      "Requested media asset was not found.",
    );
  }

  const siteId = encodeURIComponent(rawSiteId);
  const assetId = encodeURIComponent(rawAssetId);
  const proxyFn = options?.proxyImpl ?? proxyDataPlaneRequest;
  const backendResp = await proxyFn(
    `/api/v1/sites/${siteId}/media/${assetId}`,
    request,
    options,
  );

  if (backendResp.status !== 302) {
    return backendResp;
  }

  const locationUrl = backendResp.headers.get("location")?.trim() ?? "";
  const mimeHint = backendResp.headers.get("x-awb-media-mime")?.trim() ?? "";
  const dispositionHint =
    backendResp.headers.get("x-awb-media-disposition")?.trim() ?? "";
  const filenameHint =
    backendResp.headers.get("x-awb-media-filename")?.trim() ?? "";

  if (
    !locationUrl ||
    !isAllowedMediaRedirectTarget(locationUrl, options?.envOverride) ||
    !shouldStreamMediaSameOrigin(mimeHint, dispositionHint)
  ) {
    return backendResp;
  }

  const fetchImpl = options?.fetchImpl ?? fetch;
  const maxBytes = options?.maxProxyBytes ?? MAX_SAME_ORIGIN_MEDIA_BYTES;
  const method = request.method.toUpperCase() === "HEAD" ? "HEAD" : "GET";

  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), MEDIA_FETCH_TIMEOUT_MS);
  let mediaResp: Response;
  try {
    mediaResp = await fetchImpl(locationUrl, {
      method,
      redirect: "follow",
      signal: controller.signal,
    });
  } catch {
    return jsonErrorResponse(
      502,
      "media_fetch_failed",
      "Unable to retrieve media asset.",
    );
  } finally {
    clearTimeout(timeoutId);
  }

  if (!mediaResp.ok) {
    try {
      await mediaResp.body?.cancel();
    } catch {
      // Ignore stream cancel error
    }
    return jsonErrorResponse(
      mediaResp.status === 404 ? 404 : 502,
      "media_fetch_failed",
      "Unable to retrieve media asset.",
    );
  }

  const contentLengthRaw = mediaResp.headers.get("content-length");
  const contentLength = contentLengthRaw ? Number.parseInt(contentLengthRaw, 10) : NaN;
  const upstreamMime =
    (mediaResp.headers.get("content-type") ?? "").split(";", 1)[0].trim().toLowerCase();
  const effectiveMime = upstreamMime || mimeHint.toLowerCase() || "application/octet-stream";

  if (
    (Number.isFinite(contentLength) && contentLength > maxBytes) ||
    effectiveMime.startsWith("video/") ||
    effectiveMime.startsWith("audio/")
  ) {
    try {
      await mediaResp.body?.cancel();
    } catch {
      // Ignore stream cancel error
    }
    return backendResp;
  }

  const isHtml = effectiveMime === "text/html" || effectiveMime === "application/xhtml+xml";
  const isAttachment =
    dispositionHint.toLowerCase() === "attachment" ||
    effectiveMime === "application/pdf" ||
    isHtml;
  const cleanFilename = sanitizeHeaderFilename(filenameHint, effectiveMime);

  const headers = new Headers();
  headers.set("Content-Type", effectiveMime);
  headers.set(
    "Content-Disposition",
    `${isAttachment ? "attachment" : "inline"}; filename="${cleanFilename}"`,
  );
  headers.set("X-Content-Type-Options", "nosniff");
  headers.set("X-AWB-Media-Asset-Id", rawAssetId);
  headers.set("X-AWB-Media-Proxy", "same-origin");
  if (contentLengthRaw && Number.isFinite(contentLength) && contentLength >= 0) {
    headers.set("Content-Length", String(contentLength));
  }
  const etag = mediaResp.headers.get("etag");
  if (etag) {
    headers.set("ETag", etag);
  }
  if (isAttachment) {
    headers.set("Cache-Control", "private, no-store");
    headers.set("X-Robots-Tag", "noindex, nofollow");
    headers.set("Content-Security-Policy", "default-src 'none'; sandbox");
  } else {
    headers.set(
      "Cache-Control",
      "public, max-age=3600, s-maxage=86400, stale-while-revalidate=300",
    );
    if (effectiveMime === "image/svg+xml") {
      headers.set("Content-Security-Policy", "default-src 'none'; sandbox");
    }
  }

  return new Response(method === "HEAD" ? null : mediaResp.body, {
    status: 200,
    headers,
  });
}
