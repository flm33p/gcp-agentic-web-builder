import {
  applySecurityHeaders,
  buildContentSecurityPolicy,
  isFxPreviewPath,
} from "../src/lib/security-headers.ts";
import {
  buildSiteSitemapEntries,
  buildSitemapXml,
  escapeXml,
} from "../src/lib/sitemap.ts";
import { buildRobotsTxt } from "../src/lib/robots.ts";
import type { SiteSpec } from "../src/types/openapi.ts";

interface AssertHelper {
  ok(cond: unknown, msg?: string): asserts cond;
  equal<T>(actual: T, expected: T, msg?: string): void;
}

const assert: AssertHelper = {
  ok(cond: unknown, msg = "Expected truthy value"): asserts cond {
    if (!cond) throw new Error(msg);
  },
  equal<T>(actual: T, expected: T, msg?: string): void {
    if (!Object.is(actual, expected)) {
      throw new Error(
        msg ?? `Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`,
      );
    }
  },
};

Deno.test("CSP includes required hardening and compatibility directives on public routes", () => {
  const csp = buildContentSecurityPolicy({ pathname: "/" });
  assert.ok(csp.includes("default-src 'self'"));
  assert.ok(csp.includes("script-src 'self' 'unsafe-inline' https://static.cloudflareinsights.com"));
  assert.ok(csp.includes("style-src 'self' 'unsafe-inline'"));
  assert.ok(csp.includes("img-src 'self' data: blob: https:"));
  assert.ok(csp.includes("font-src 'self' data:"));
  assert.ok(csp.includes("media-src 'self' blob: https://storage.googleapis.com"));
  assert.ok(csp.includes("connect-src 'self' https://cloudflareinsights.com"));
  assert.ok(csp.includes("frame-src 'self' blob: https://www.youtube-nocookie.com"));
  assert.ok(csp.includes("object-src 'none'"));
  assert.ok(csp.includes("base-uri 'self'"));
  assert.ok(csp.includes("form-action 'self'"));
  assert.ok(csp.includes("frame-ancestors 'none'"));
});

Deno.test("CSP allows studio and builder framing exclusively on /preview/fx", () => {
  assert.equal(isFxPreviewPath("/preview/fx"), true);
  assert.equal(isFxPreviewPath("/preview/fx/"), true);
  assert.equal(isFxPreviewPath("/"), false);
  assert.equal(isFxPreviewPath("/sites/demo"), false);

  const prodCsp = buildContentSecurityPolicy({
    pathname: "/preview/fx",
    publicBaseDomain: "flm33p.com",
  });
  assert.ok(
    prodCsp.includes(
      "frame-ancestors 'self' https://studio.flm33p.com https://builder.flm33p.com",
    ),
  );

  const localCsp = buildContentSecurityPolicy({ pathname: "/preview/fx" });
  assert.ok(
    localCsp.includes(
      "frame-ancestors 'self' http://localhost:* http://127.0.0.1:*",
    ),
  );
});

Deno.test("applySecurityHeaders sets defaults, omits X-Frame-Options on /preview/fx, and preserves stricter CSP", () => {
  const normalResp = applySecurityHeaders(new Response("<html></html>"), "/");
  assert.ok(normalResp.headers.get("Content-Security-Policy")?.includes("frame-ancestors 'none'"));
  assert.equal(normalResp.headers.get("X-Frame-Options"), "DENY");
  assert.equal(normalResp.headers.get("X-Content-Type-Options"), "nosniff");
  assert.equal(normalResp.headers.get("Referrer-Policy"), "strict-origin-when-cross-origin");
  assert.equal(
    normalResp.headers.get("Permissions-Policy"),
    "camera=(), microphone=(), geolocation=()",
  );

  const fxResp = applySecurityHeaders(new Response("<html></html>"), "/preview/fx", {
    publicBaseDomain: "flm33p.com",
  });
  assert.equal(fxResp.headers.get("X-Frame-Options"), null);
  assert.ok(
    fxResp.headers
      .get("Content-Security-Policy")
      ?.includes("https://studio.flm33p.com"),
  );

  const mediaResp = applySecurityHeaders(
    new Response("pdf", {
      headers: {
        "Content-Security-Policy": "default-src 'none'; sandbox",
      },
    }),
    "/api/sites/demo/media/abc123def456",
  );
  assert.equal(
    mediaResp.headers.get("Content-Security-Policy"),
    "default-src 'none'; sandbox",
  );
  assert.equal(mediaResp.headers.get("X-Frame-Options"), "DENY");
});

Deno.test("sitemap helpers escape XML, handle null spec, and format published_at lastmod", () => {
  assert.equal(
    escapeXml(`https://example.com/?a=1&b="2"&c='3'<x>`),
    "https://example.com/?a=1&amp;b=&quot;2&quot;&amp;c=&apos;3&apos;&lt;x&gt;",
  );
  assert.equal(
    buildSiteSitemapEntries({ origin: "https://flm33p.com", spec: null }).length,
    0,
  );
  const minimalSpec = {
    published_at: "2026-12-25T10:15:30Z",
  } as SiteSpec;
  const entries = buildSiteSitemapEntries({
    origin: "https://flm33p.com/",
    spec: minimalSpec,
  });
  assert.equal(entries.length, 1);
  assert.equal(entries[0].loc, "https://flm33p.com/");
  assert.equal(entries[0].lastmod, "2026-12-25");

  const xml = buildSitemapXml(entries);
  assert.ok(xml.startsWith('<?xml version="1.0" encoding="UTF-8"?>'));
  assert.ok(xml.includes('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'));
  assert.ok(xml.includes("<loc>https://flm33p.com/</loc>"));
  assert.ok(xml.includes("<lastmod>2026-12-25</lastmod>"));
  assert.ok(xml.includes("<changefreq>weekly</changefreq>"));
  assert.ok(xml.includes("<priority>1.0</priority>"));
});

Deno.test("buildRobotsTxt disallows /api/ and /preview/ and includes Sitemap when origin is valid", () => {
  const withOrigin = buildRobotsTxt("https://flm33p.com/");
  assert.equal(
    withOrigin,
    "User-agent: *\nAllow: /\nDisallow: /api/\nDisallow: /preview/\n\nSitemap: https://flm33p.com/sitemap.xml\n",
  );

  const withoutOrigin = buildRobotsTxt(null);
  assert.equal(
    withoutOrigin,
    "User-agent: *\nAllow: /\nDisallow: /api/\nDisallow: /preview/\n",
  );
  assert.equal(withoutOrigin.includes("Sitemap:"), false);
});
