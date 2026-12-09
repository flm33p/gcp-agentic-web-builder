import test from "node:test";
import assert from "node:assert/strict";
import worker from "./hybrid_lb.js";

function createMockCacheStorage() {
  const store = new Map();
  return {
    store,
    default: {
      async match(req) {
        const key = typeof req === "string" ? req : req.url;
        const entry = store.get(key);
        if (!entry) return undefined;
        return new Response(entry.body, {
          status: entry.status,
          statusText: entry.statusText,
          headers: new Headers(entry.headers),
        });
      },
      async put(req, resp) {
        const key = typeof req === "string" ? req : req.url;
        const body = await resp.text();
        store.set(key, {
          body,
          status: resp.status,
          statusText: resp.statusText,
          headers: Array.from(resp.headers.entries()),
        });
      },
      async delete(req) {
        const key = typeof req === "string" ? req : req.url;
        return store.delete(key);
      },
    },
  };
}

const baseEnv = {
  GCP_ORIGIN: "https://awb-web-engine-123.us-central1.run.app",
  ADMIN_PANEL_ORIGIN: "https://awb-admin-panel-123.us-central1.run.app",
  DEMO_PANEL_ORIGIN: "https://awb-demo-admin-panel-123.us-central1.run.app",
  PUBLIC_BASE_DOMAIN: "example.com",
  ORIGIN_VERIFY_SECRET: "test-origin-secret",
};

test("public GET stores primary and stale cache keys, then serves HIT", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let fetchCount = 0;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    fetchCount += 1;
    return new Response("<html>portfolio</html>", {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  };

  try {
    const req1 = new Request("https://example.com/", {
      headers: { "Accept-Language": "es-ES,es;q=0.9" },
    });
    const pending = [];
    const resp1 = await worker.fetch(req1, baseEnv, {
      waitUntil: (p) => pending.push(p),
    });
    await Promise.all(pending);

    assert.equal(resp1.status, 200);
    assert.equal(resp1.headers.get("X-AWB-Edge-Cache"), "MISS");
    assert.equal(resp1.headers.get("X-Failover-Triggered"), "false");
    assert.equal(fetchCount, 1);
    assert.equal(mockCaches.store.size, 2);
    assert.ok(mockCaches.store.has("https://example.com/?__awb_lang=es"));
    assert.ok(mockCaches.store.has("https://example.com/?__awb_lang=es&__awb_stale=1"));

    const req2 = new Request("https://example.com/", {
      headers: { "Accept-Language": "es-ES,es;q=0.9" },
    });
    const resp2 = await worker.fetch(req2, baseEnv, { waitUntil: () => {} });
    assert.equal(resp2.status, 200);
    assert.equal(resp2.headers.get("X-AWB-Edge-Cache"), "HIT");
    assert.equal(fetchCount, 1);
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("serves STALE fallback when primary expires and origin returns 503", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let returnError = false;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    if (returnError) {
      return new Response("upstream down", { status: 503 });
    }
    return new Response("<html>cached body</html>", {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60",
      },
    });
  };

  try {
    const pending = [];
    const warm = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: (p) => pending.push(p),
    });
    await Promise.all(pending);
    assert.equal(warm.status, 200);

    // Simulate primary TTL expiry while stale copy remains available
    await mockCaches.default.delete("https://example.com/?__awb_lang=es");
    returnError = true;

    const staleResp = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: () => {},
    });
    assert.equal(staleResp.status, 200);
    assert.equal(staleResp.headers.get("X-AWB-Edge-Cache"), "STALE");
    assert.equal(staleResp.headers.get("X-Failover-Triggered"), "true");
    assert.match(staleResp.headers.get("Warning") || "", /110/);
    assert.equal(await staleResp.text(), "<html>cached body</html>");
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("serves STALE fallback when origin fetch throws (network/timeout)", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let shouldThrow = false;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    if (shouldThrow) {
      const err = new Error("aborted");
      err.name = "AbortError";
      throw err;
    }
    return new Response("<html>subdomain body</html>", {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60",
      },
    });
  };

  try {
    const pending = [];
    await worker.fetch(new Request("https://demo.example.com/"), baseEnv, {
      waitUntil: (p) => pending.push(p),
    });
    await Promise.all(pending);

    await mockCaches.default.delete("https://demo.example.com/?__awb_lang=es");
    shouldThrow = true;

    const staleResp = await worker.fetch(new Request("https://demo.example.com/"), baseEnv, {
      waitUntil: () => {},
    });
    assert.equal(staleResp.status, 200);
    assert.equal(staleResp.headers.get("X-AWB-Edge-Cache"), "STALE");
    assert.equal(staleResp.headers.get("X-Failover-Triggered"), "true");
    assert.equal(staleResp.headers.get("X-LB-Strategy"), "wildcard-subdomain");
    assert.equal(await staleResp.text(), "<html>subdomain body</html>");
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("returns sanitized 504 JSON without detail when no stale copy exists", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    const err = new Error("secret upstream host https://internal.run.app timed out");
    err.name = "AbortError";
    throw err;
  };

  try {
    const resp = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: () => {},
    });
    assert.equal(resp.status, 504);
    assert.equal(resp.headers.get("X-Failover-Triggered"), "false");
    assert.equal(resp.headers.get("X-AWB-Edge-Cache"), "BYPASS");
    const payload = await resp.json();
    assert.equal(payload.error, "origin_timeout");
    assert.equal("detail" in payload, false);
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});
