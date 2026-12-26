export interface SecurityHeaderOptions {
  pathname?: string;
  publicBaseDomain?: string | null;
}

const VALID_HOSTNAME_RE = /^[a-z0-9.-]+$/;

export function isFxPreviewPath(pathname: string): boolean {
  const clean = (pathname || "").trim();
  return clean === "/preview/fx" || clean.startsWith("/preview/fx/");
}

function normalizeBaseDomain(raw: string | null | undefined): string | null {
  const cleaned = (raw ?? "")
    .trim()
    .toLowerCase()
    .replace(/^https?:\/\//, "")
    .replace(/\/.*$/, "")
    .replace(/:\d+$/, "");
  if (!cleaned || !VALID_HOSTNAME_RE.test(cleaned)) {
    return null;
  }
  return cleaned;
}

export function buildContentSecurityPolicy(
  options: SecurityHeaderOptions = {},
): string {
  const pathname = options.pathname ?? "/";
  const baseDomain = normalizeBaseDomain(options.publicBaseDomain);

  let frameAncestors = "frame-ancestors 'none'";
  if (isFxPreviewPath(pathname)) {
    frameAncestors = baseDomain
      ? `frame-ancestors 'self' https://studio.${baseDomain} https://builder.${baseDomain}`
      : "frame-ancestors 'self' http://localhost:* http://127.0.0.1:*";
  }

  return [
    "default-src 'self'",
    "script-src 'self' 'unsafe-inline' https://static.cloudflareinsights.com",
    "style-src 'self' 'unsafe-inline'",
    "img-src 'self' data: blob: https:",
    "font-src 'self' data:",
    "media-src 'self' blob: https://storage.googleapis.com",
    "connect-src 'self' https://cloudflareinsights.com",
    "frame-src 'self' blob: https://www.youtube-nocookie.com",
    "object-src 'none'",
    "base-uri 'self'",
    "form-action 'self'",
    frameAncestors,
  ].join("; ");
}

export function applySecurityHeaders(
  response: Response,
  pathname: string,
  options: { publicBaseDomain?: string | null } = {},
): Response {
  const headers = new Headers(response.headers);

  if (!headers.has("Content-Security-Policy")) {
    headers.set(
      "Content-Security-Policy",
      buildContentSecurityPolicy({
        pathname,
        publicBaseDomain: options.publicBaseDomain,
      }),
    );
  }
  if (!headers.has("X-Content-Type-Options")) {
    headers.set("X-Content-Type-Options", "nosniff");
  }
  if (!headers.has("Referrer-Policy")) {
    headers.set("Referrer-Policy", "strict-origin-when-cross-origin");
  }
  if (!headers.has("Permissions-Policy")) {
    headers.set("Permissions-Policy", "camera=(), microphone=(), geolocation=()");
  }
  if (!isFxPreviewPath(pathname) && !headers.has("X-Frame-Options")) {
    headers.set("X-Frame-Options", "DENY");
  }

  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}
