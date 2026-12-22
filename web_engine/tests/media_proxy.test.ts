import {
  isAllowedMediaRedirectTarget,
  proxyMediaAssetRequest,
} from "../src/lib/media-proxy.ts";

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

Deno.test("same-origin media proxy streams PDF without exposing GCS URL or bucket", async () => {
  const calls: string[] = [];
  const fakeFetch: typeof fetch = async (input) => {
    const url =
      typeof input === "string"
        ? input
        : input instanceof URL
          ? input.toString()
          : input.url;
    calls.push(url);
    if (url.includes("/api/v1/sites/portfolio-flm33p/media/8c7e15d53f6b")) {
      return new Response(null, {
        status: 302,
        headers: {
          Location:
            "https://storage.googleapis.com/agentic-web-builder-awb-media-prod/drafts/bp-4c90b8836374/8c7e15d53f6b-cv_FranciscoLatorreMena.pdf?X-Goog-Signature=deadbeef",
          "X-AWB-Media-Filename": "cv_FranciscoLatorreMena.pdf",
          "X-AWB-Media-Mime": "application/pdf",
          "X-AWB-Media-Disposition": "attachment",
        },
      });
    }
    if (url.startsWith("https://storage.googleapis.com/")) {
      return new Response(new Uint8Array([0x25, 0x50, 0x44, 0x46]), {
        status: 200,
        headers: {
          "Content-Type": "application/pdf",
          "Content-Length": "4",
          "x-goog-generation": "12345",
        },
      });
    }
    return new Response("not found", { status: 404 });
  };

  const req = new Request(
    "https://flm33p.com/api/sites/portfolio-flm33p/media/8c7e15d53f6b",
  );
  const resp = await proxyMediaAssetRequest("portfolio-flm33p", "8c7e15d53f6b", req, {
    envOverride: { BACKEND_API_URL: "http://backend.local" },
    fetchImpl: fakeFetch,
  });

  assert.equal(resp.status, 200);
  assert.equal(resp.headers.get("location"), null);
  assert.equal(resp.headers.get("x-goog-generation"), null);
  assert.equal(resp.headers.get("content-type"), "application/pdf");
  assert.equal(
    resp.headers.get("content-disposition"),
    'attachment; filename="cv_FranciscoLatorreMena.pdf"',
  );
  assert.equal(resp.headers.get("cache-control"), "private, no-store");
  assert.equal(resp.headers.get("x-robots-tag"), "noindex, nofollow");
  assert.equal(resp.headers.get("x-content-type-options"), "nosniff");
  assert.equal(resp.headers.get("x-awb-media-proxy"), "same-origin");
  assert.ok((resp.headers.get("content-security-policy") ?? "").includes("sandbox"));
  const bytes = new Uint8Array(await resp.arrayBuffer());
  assert.equal(bytes.length, 4);
  assert.equal(calls.length, 2);
});

Deno.test("same-origin media proxy streams small images inline and caches them", async () => {
  const fakeFetch: typeof fetch = async (input) => {
    const url =
      typeof input === "string"
        ? input
        : input instanceof URL
          ? input.toString()
          : input.url;
    if (url.includes("/api/v1/sites/portfolio-flm33p/media/caed090431d7")) {
      return new Response(null, {
        status: 302,
        headers: {
          Location:
            "https://storage.googleapis.com/agentic-web-builder-awb-media-prod/sites/portfolio-flm33p/media/caed090431d7-hero.webp?X-Goog-Signature=abc",
          "X-AWB-Media-Filename": "hero.webp",
          "X-AWB-Media-Mime": "image/webp",
          "X-AWB-Media-Disposition": "inline",
        },
      });
    }
    return new Response(new Uint8Array([1, 2, 3]), {
      status: 200,
      headers: {
        "Content-Type": "image/webp",
        "Content-Length": "3",
        ETag: '"v1"',
      },
    });
  };

  const req = new Request(
    "https://flm33p.com/api/sites/portfolio-flm33p/media/caed090431d7",
  );
  const resp = await proxyMediaAssetRequest("portfolio-flm33p", "caed090431d7", req, {
    envOverride: { BACKEND_API_URL: "http://backend.local" },
    fetchImpl: fakeFetch,
  });

  assert.equal(resp.status, 200);
  assert.equal(resp.headers.get("content-type"), "image/webp");
  assert.equal(resp.headers.get("content-disposition"), 'inline; filename="hero.webp"');
  assert.ok((resp.headers.get("cache-control") ?? "").includes("public, max-age=3600"));
  assert.equal(resp.headers.get("x-robots-tag"), null);
  assert.equal(resp.headers.get("etag"), '"v1"');
});

Deno.test("same-origin media proxy keeps 302 redirect for videos and files > 5 MB", async () => {
  const signedVideoUrl =
    "https://storage.googleapis.com/test-bucket/sites/demo/media/abc123def456-demo.mp4?X-Goog-Signature=vid";
  const signedHugeImgUrl =
    "https://storage.googleapis.com/test-bucket/sites/demo/media/abc123def457-huge.png?X-Goog-Signature=big";

  const fakeFetch: typeof fetch = async (input) => {
    const url =
      typeof input === "string"
        ? input
        : input instanceof URL
          ? input.toString()
          : input.url;
    if (url.includes("/api/v1/sites/demo/media/abc123def456")) {
      return new Response(null, {
        status: 302,
        headers: {
          Location: signedVideoUrl,
          "X-AWB-Media-Filename": "demo.mp4",
          "X-AWB-Media-Mime": "video/mp4",
          "X-AWB-Media-Disposition": "inline",
        },
      });
    }
    if (url.includes("/api/v1/sites/demo/media/abc123def457")) {
      return new Response(null, {
        status: 302,
        headers: {
          Location: signedHugeImgUrl,
          "X-AWB-Media-Filename": "huge.png",
          "X-AWB-Media-Mime": "image/png",
          "X-AWB-Media-Disposition": "inline",
        },
      });
    }
    return new Response(new Uint8Array([0]), {
      status: 200,
      headers: {
        "Content-Type": "image/png",
        "Content-Length": String(6 * 1024 * 1024),
      },
    });
  };

  const vidResp = await proxyMediaAssetRequest(
    "demo",
    "abc123def456",
    new Request("https://flm33p.com/api/sites/demo/media/abc123def456"),
    { envOverride: { BACKEND_API_URL: "http://backend.local" }, fetchImpl: fakeFetch },
  );
  assert.equal(vidResp.status, 302);
  assert.equal(vidResp.headers.get("location"), signedVideoUrl);

  const hugeResp = await proxyMediaAssetRequest(
    "demo",
    "abc123def457",
    new Request("https://flm33p.com/api/sites/demo/media/abc123def457"),
    { envOverride: { BACKEND_API_URL: "http://backend.local" }, fetchImpl: fakeFetch },
  );
  assert.equal(hugeResp.status, 302);
  assert.equal(hugeResp.headers.get("location"), signedHugeImgUrl);
});

Deno.test("same-origin media proxy blocks SSRF redirect hosts and invalid asset_id", async () => {
  assert.equal(
    isAllowedMediaRedirectTarget("http://169.254.169.254/computeMetadata/v1/"),
    false,
  );
  assert.equal(isAllowedMediaRedirectTarget("https://evil.example/cv.pdf"), false);
  assert.equal(
    isAllowedMediaRedirectTarget("https://storage.googleapis.com/bucket/file.pdf"),
    true,
  );

  const invalidResp = await proxyMediaAssetRequest(
    "demo",
    "../secret",
    new Request("https://flm33p.com/api/sites/demo/media/.."),
  );
  assert.equal(invalidResp.status, 404);
});
