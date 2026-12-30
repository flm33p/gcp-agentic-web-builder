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

    const staleResp = await worker.fetch(new Request("https://example.com/"), baseEnv, {});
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

    const staleResp = await worker.fetch(new Request("https://demo.example.com/"), baseEnv, {});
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

test("proactive SWR serves STALE immediately without blocking and refreshes in background", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let version = 1;
  let releaseSlowFetch;
  let blockOrigin = false;
  let fetchCalls = 0;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    fetchCalls += 1;
    if (blockOrigin) {
      await new Promise((resolve) => {
        releaseSlowFetch = resolve;
      });
    }
    return new Response(`<html>portfolio v${version}</html>`, {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  };

  try {
    const warmPending = [];
    const warm = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: (p) => warmPending.push(p),
    });
    await Promise.all(warmPending);
    assert.equal(warm.status, 200);
    assert.equal(fetchCalls, 1);

    await mockCaches.default.delete("https://example.com/?__awb_lang=es");
    version = 2;
    blockOrigin = true;

    const bgPending = [];
    const swrResp = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: (p) => bgPending.push(p),
    });
    // Responds immediately before the slow origin resolves
    assert.equal(swrResp.status, 200);
    assert.equal(swrResp.headers.get("X-AWB-Edge-Cache"), "STALE");
    assert.equal(swrResp.headers.get("X-Failover-Triggered"), "false");
    assert.equal(swrResp.headers.get("X-AWB-Revalidate"), "background");
    assert.match(swrResp.headers.get("Warning") || "", /110/);
    assert.equal(await swrResp.text(), "<html>portfolio v1</html>");
    assert.equal(bgPending.length, 1);

    releaseSlowFetch();
    await Promise.all(bgPending);
    assert.equal(fetchCalls, 2);

    const hitResp = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: () => {},
    });
    assert.equal(hitResp.status, 200);
    assert.equal(hitResp.headers.get("X-AWB-Edge-Cache"), "HIT");
    assert.equal(await hitResp.text(), "<html>portfolio v2</html>");
    assert.equal(fetchCalls, 2);
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("background SWR keeps stale on transient 503 but purges on intentional maintenance", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let originMode = "ok";

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    if (originMode === "transient_503") {
      return new Response("upstream busy", { status: 503 });
    }
    if (originMode === "maintenance_503") {
      return new Response("maintenance", {
        status: 503,
        headers: {
          "Cache-Control": "no-store, no-cache, must-revalidate",
          "X-AWB-Maintenance": "true",
        },
      });
    }
    return new Response("<html>portfolio ok</html>", {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  };

  try {
    const warmPending = [];
    await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: (p) => warmPending.push(p),
    });
    await Promise.all(warmPending);

    const primaryKey = "https://example.com/?__awb_lang=es";
    const staleKey = "https://example.com/?__awb_lang=es&__awb_stale=1";
    await mockCaches.default.delete(primaryKey);

    originMode = "transient_503";
    const transientPending = [];
    const r1 = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: (p) => transientPending.push(p),
    });
    await Promise.all(transientPending);
    assert.equal(r1.status, 200);
    assert.equal(r1.headers.get("X-AWB-Edge-Cache"), "STALE");
    assert.ok(mockCaches.store.has(staleKey));

    originMode = "maintenance_503";
    const maintPending = [];
    const r2 = await worker.fetch(new Request("https://example.com/"), baseEnv, {
      waitUntil: (p) => maintPending.push(p),
    });
    await Promise.all(maintPending);
    assert.equal(r2.status, 200);
    assert.equal(mockCaches.store.has(staleKey), false);
    assert.equal(mockCaches.store.has(primaryKey), false);
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("proactive SWR deduplicates concurrent background revalidations for the same key", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let fetchCalls = 0;
  let blockOrigin = false;
  let releaseSlowFetch;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    fetchCalls += 1;
    if (blockOrigin) {
      await new Promise((resolve) => {
        releaseSlowFetch = resolve;
      });
    }
    return new Response("<html>deduped</html>", {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  };

  try {
    const warmPending = [];
    await worker.fetch(new Request("https://dedup.example.com/"), baseEnv, {
      waitUntil: (p) => warmPending.push(p),
    });
    await Promise.all(warmPending);
    assert.equal(fetchCalls, 1);

    await mockCaches.default.delete("https://dedup.example.com/?__awb_lang=es");
    blockOrigin = true;

    const pending = [];
    const [respA, respB] = await Promise.all([
      worker.fetch(new Request("https://dedup.example.com/"), baseEnv, {
        waitUntil: (p) => pending.push(p),
      }),
      worker.fetch(new Request("https://dedup.example.com/"), baseEnv, {
        waitUntil: (p) => pending.push(p),
      }),
    ]);

    assert.equal(respA.headers.get("X-AWB-Edge-Cache"), "STALE");
    assert.equal(respB.headers.get("X-AWB-Edge-Cache"), "STALE");
    assert.equal(pending.length, 1);

    releaseSlowFetch();
    await Promise.all(pending);
    assert.equal(fetchCalls, 2);
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("media 302 signed URL redirects cache primary key but never store staleKey", async () => {
  const mockCaches = createMockCacheStorage();
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () =>
    new Response(null, {
      status: 302,
      headers: {
        Location: "https://storage.googleapis.com/bucket/signed-object",
        "Cache-Control": "public, max-age=1800",
      },
    });

  try {
    const pending = [];
    const resp = await worker.fetch(
      new Request("https://example.com/api/sites/demo/media/img-1"),
      baseEnv,
      { waitUntil: (p) => pending.push(p) },
    );
    await Promise.all(pending);

    assert.equal(resp.status, 302);
    assert.equal(resp.headers.get("X-AWB-Edge-Cache"), "MISS");
    assert.ok(mockCaches.store.has("https://example.com/api/sites/demo/media/img-1"));
    assert.equal(
      mockCaches.store.has("https://example.com/api/sites/demo/media/img-1?__awb_stale=1"),
      false,
    );
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

function createMockKvNamespace() {
  const store = new Map();
  let putCount = 0;
  let deleteCount = 0;
  return {
    store,
    get putCount() {
      return putCount;
    },
    get deleteCount() {
      return deleteCount;
    },
    async get(key, opts) {
      const raw = store.get(key);
      if (raw === undefined) return null;
      if (opts && opts.type === "json") {
        return JSON.parse(raw);
      }
      return raw;
    },
    async put(key, value) {
      putCount += 1;
      store.set(key, String(value));
    },
    async delete(key) {
      deleteCount += 1;
      store.delete(key);
    },
  };
}

test("global KV mirror serves KV-HIT on cold PoP without calling origin and hydrates local cache", async () => {
  const mockCaches = createMockCacheStorage();
  const mockKv = createMockKvNamespace();
  const envWithKv = { ...baseEnv, EDGE_MIRROR_KV: mockKv };
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let fetchCount = 0;

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    fetchCount += 1;
    return new Response("<html>root portfolio es</html>", {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  };

  try {
    // First visit on PoP A populates both caches.default and global KV
    const p1 = [];
    const r1 = await worker.fetch(new Request("https://example.com/"), envWithKv, {
      waitUntil: (p) => p1.push(p),
    });
    await Promise.all(p1);
    assert.equal(r1.status, 200);
    assert.equal(r1.headers.get("X-AWB-Edge-Cache"), "MISS");
    assert.equal(fetchCount, 1);
    assert.ok(mockKv.store.has("mirror:v1:example.com:/:es"));

    // Simulate cold PoP B (caches.default completely empty) on canonical apex domain
    mockCaches.store.clear();
    const p2 = [];
    const r2 = await worker.fetch(new Request("https://example.com/"), envWithKv, {
      waitUntil: (p) => p2.push(p),
    });
    await Promise.all(p2);
    assert.equal(r2.status, 200);
    assert.equal(r2.headers.get("X-AWB-Edge-Cache"), "KV-HIT");
    assert.equal(await r2.text(), "<html>root portfolio es</html>");
    assert.equal(fetchCount, 1);
    assert.ok(mockCaches.store.has("https://example.com/?__awb_lang=es"));
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("redirects www.<domain> GET/HEAD requests with 301 to canonical apex domain", async () => {
  const originalFetch = globalThis.fetch;
  let fetchCount = 0;
  globalThis.fetch = async () => {
    fetchCount += 1;
    return new Response("should not be called", { status: 200 });
  };

  try {
    const resp = await worker.fetch(
      new Request("https://www.example.com/api/sites/portfolio/media/abc?dl=1"),
      baseEnv,
      {},
    );
    assert.equal(resp.status, 301);
    assert.equal(
      resp.headers.get("Location"),
      "https://example.com/api/sites/portfolio/media/abc?dl=1",
    );
    assert.equal(resp.headers.get("X-AWB-Edge-Cache"), "REDIRECT");
    assert.equal(fetchCount, 0);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test("stale KV mirror entry serves KV-STALE immediately and refreshes KV in background", async () => {
  const mockCaches = createMockCacheStorage();
  const mockKv = createMockKvNamespace();
  const envWithKv = { ...baseEnv, EDGE_MIRROR_KV: mockKv };
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  let fetchCount = 0;

  // Seed an old KV snapshot (>15 min old)
  mockKv.store.set(
    "mirror:v1:sub.example.com:/:en",
    JSON.stringify({
      status: 200,
      statusText: "OK",
      headers: [
        ["content-type", "text/html; charset=utf-8"],
        ["cache-control", "public, max-age=60, s-maxage=300"],
      ],
      body: "<html>old snapshot</html>",
      storedAtMs: Date.now() - 30 * 60 * 1000,
    }),
  );

  globalThis.caches = mockCaches;
  globalThis.fetch = async () => {
    fetchCount += 1;
    return new Response("<html>fresh snapshot</html>", {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  };

  try {
    const bg = [];
    const req = new Request("https://sub.example.com/", {
      headers: { "Accept-Language": "en-US,en;q=0.9" },
    });
    const resp = await worker.fetch(req, envWithKv, {
      waitUntil: (p) => bg.push(p),
    });
    assert.equal(resp.status, 200);
    assert.equal(resp.headers.get("X-AWB-Edge-Cache"), "KV-STALE");
    assert.equal(resp.headers.get("X-AWB-Revalidate"), "background");
    assert.equal(await resp.text(), "<html>old snapshot</html>");

    await Promise.all(bg);
    assert.equal(fetchCount, 1);
    const updated = JSON.parse(mockKv.store.get("mirror:v1:sub.example.com:/:en"));
    assert.equal(updated.body, "<html>fresh snapshot</html>");
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});

test("protected /__awb_edge/purge enforces ORIGIN_VERIFY_SECRET, purges KV, and warms ES/EN", async () => {
  const mockCaches = createMockCacheStorage();
  const mockKv = createMockKvNamespace();
  const envWithKv = { ...baseEnv, EDGE_MIRROR_KV: mockKv };
  const originalCaches = globalThis.caches;
  const originalFetch = globalThis.fetch;
  const warmedLangs = [];

  mockKv.store.set("mirror:v1:example.com:/:es", JSON.stringify({ body: "old es", storedAtMs: Date.now() }));
  mockKv.store.set("mirror:v1:example.com:/:en", JSON.stringify({ body: "old en", storedAtMs: Date.now() }));

  globalThis.caches = mockCaches;
  globalThis.fetch = async (req) => {
    const langHdr = req.headers.get("accept-language") || "";
    const lang = langHdr.startsWith("en") ? "en" : "es";
    warmedLangs.push(lang);
    return new Response(`<html>warmed ${lang}</html>`, {
      status: 200,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  };

  try {
    // Missing/wrong secret -> 403
    const forbidden = await worker.fetch(
      new Request("https://example.com/__awb_edge/purge", {
        method: "POST",
        headers: { "X-AWB-Origin-Verify": "wrong-secret" },
      }),
      envWithKv,
      { waitUntil: () => {} },
    );
    assert.equal(forbidden.status, 403);
    assert.ok(mockKv.store.has("mirror:v1:example.com:/:es"));

    // Valid secret with warm=true -> deletes ES+EN and warms fresh copies
    const pending = [];
    const ok = await worker.fetch(
      new Request("https://example.com/__awb_edge/purge", {
        method: "POST",
        headers: {
          "X-AWB-Origin-Verify": baseEnv.ORIGIN_VERIFY_SECRET,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ paths: ["/"], warm: true }),
      }),
      envWithKv,
      { waitUntil: (p) => pending.push(p) },
    );
    assert.equal(ok.status, 200);
    const payload = await ok.json();
    assert.equal(payload.purged, true);
    assert.equal(payload.kv_keys_deleted, 2);
    assert.equal(payload.warming, true);

    await Promise.all(pending);
    assert.deepEqual(warmedLangs.sort(), ["en", "es"]);
    assert.equal(
      JSON.parse(mockKv.store.get("mirror:v1:example.com:/:es")).body,
      "<html>warmed es</html>",
    );
    assert.equal(
      JSON.parse(mockKv.store.get("mirror:v1:example.com:/:en")).body,
      "<html>warmed en</html>",
    );
  } finally {
    globalThis.caches = originalCaches;
    globalThis.fetch = originalFetch;
  }
});
