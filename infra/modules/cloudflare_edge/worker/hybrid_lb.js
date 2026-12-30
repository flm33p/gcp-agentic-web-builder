/**
 * $0/month Multi-Cloud Edge Router (Cloudflare Worker)
 * - Root `<domain>` & `www.<domain>`: direct proxy to `GCP_ORIGIN` (Cloud Run `awb-web-engine`).
 * - `studio.<domain>`: proxies to Private Admin Panel Cloud Run with proper Host header.
 * - `builder.<domain>`: proxies to Isolated Demo Panel Cloud Run with proper Host header.
 * - `*.<domain>`: dynamic wildcard proxy to `GCP_ORIGIN` forwarding `X-Forwarded-Host`.
 * - Public GET/HEAD responses with `Cache-Control: public` are cached at Cloudflare Edge (`caches.default`),
 *   backed by a global Cloudflare KV mirror (`EDGE_MIRROR_KV`) for public HTML pages (root + subdomains)
 *   to eliminate Cloud Run cold starts across all PoPs, with background SWR and protected purge/warm-up.
 */
const DIRECT_PROXY_TIMEOUT_MS = 20000;
const AI_ACTION_PROXY_TIMEOUT_MS = 95000;
const STALE_CACHE_MAX_AGE_SECONDS = 86400;
const KV_MIRROR_TTL_SECONDS = 7 * 86400;
const KV_REVALIDATE_AFTER_MS = 15 * 60 * 1000;
const KV_MAX_BODY_BYTES = 1024 * 1024;
const PURGE_ENDPOINT_PATH = "/__awb_edge/purge";
const SUPPORTED_MIRROR_LOCALES = ["es", "en"];
const inFlightRevalidations = new Set();

const isStaleEligiblePath = (incomingUrl) =>
  !incomingUrl.pathname.includes("/media/");

const isKvMirrorEligiblePath = (incomingUrl) => {
  if (incomingUrl.search) {
    return false;
  }
  const path = incomingUrl.pathname;
  if (
    path.startsWith("/api/") ||
    path.startsWith("/_astro/") ||
    path.includes("/media/") ||
    path === "/healthz" ||
    path === PURGE_ENDPOINT_PATH
  ) {
    return false;
  }
  return true;
};

const constantTimeEqual = (a, b) => {
  if (typeof a !== "string" || typeof b !== "string") {
    return false;
  }
  if (a.length === 0 || a.length !== b.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
};

export function resolveProxyTimeoutMs(pathname) {
  if (
    /^\/api\/sites\/[^/]+\/ai-action(?:\/|$)/.test(pathname) ||
    /^\/api\/v1\/(?:sites\/[^/]+\/ai-action|admin\/)/.test(pathname)
  ) {
    return AI_ACTION_PROXY_TIMEOUT_MS;
  }
  return DIRECT_PROXY_TIMEOUT_MS;
}

const parseNormalizedLocale = (acceptLanguageHeader) => {
  const raw = (acceptLanguageHeader || "").toLowerCase();
  if (raw.includes("en") && !raw.startsWith("es")) {
    return "en";
  }
  return "es";
};

const isPublicCacheableRequest = (request, incomingUrl, isRootHost, subLabel) => {
  if (request.method !== "GET" && request.method !== "HEAD") {
    return false;
  }
  if (!isRootHost && (subLabel === "studio" || subLabel === "builder")) {
    return false;
  }
  const path = incomingUrl.pathname;
  if (
    path.includes("/ai-action") ||
    path.endsWith("/events") ||
    path === "/healthz" ||
    path === PURGE_ENDPOINT_PATH
  ) {
    return false;
  }
  if (request.headers.has("authorization") || request.headers.has("cookie")) {
    return false;
  }
  return true;
};

const resolveCanonicalHost = (hostname, isRootHost, baseDomain) => {
  if (isRootHost && baseDomain) {
    return baseDomain;
  }
  if (hostname.startsWith("www.")) {
    return hostname.slice(4);
  }
  return hostname;
};

const buildKvMirrorKey = (canonicalHost, pathname, lang) =>
  `mirror:v1:${canonicalHost}:${pathname}:${lang}`;

const buildEdgeCacheKey = (incomingUrl, request, langOverride = null) => {
  const cacheUrl = new URL(incomingUrl.toString());
  if (!cacheUrl.pathname.includes("/media/")) {
    cacheUrl.searchParams.set(
      "__awb_lang",
      langOverride || parseNormalizedLocale(request.headers.get("accept-language")),
    );
  }
  return new Request(cacheUrl.toString(), { method: "GET" });
};

const buildStaleCacheKey = (incomingUrl, request, langOverride = null) => {
  const primaryReq = buildEdgeCacheKey(incomingUrl, request, langOverride);
  const staleUrl = new URL(primaryReq.url);
  staleUrl.searchParams.set("__awb_stale", "1");
  return new Request(staleUrl.toString(), { method: "GET" });
};

const buildStaleCacheResponse = (resp) => {
  const headers = new Headers(resp.headers);
  headers.set("Cache-Control", `public, max-age=${STALE_CACHE_MAX_AGE_SECONDS}`);
  return new Response(resp.body, {
    status: resp.status,
    statusText: resp.statusText,
    headers,
  });
};

const isCacheableOriginResponse = (resp) => {
  if (resp.status !== 200 && resp.status !== 302) {
    return false;
  }
  if (resp.headers.has("set-cookie")) {
    return false;
  }
  if ((resp.headers.get("x-awb-maintenance") || "").toLowerCase() === "true") {
    return false;
  }
  const cc = (resp.headers.get("cache-control") || "").toLowerCase();
  if (!cc.includes("public")) {
    return false;
  }
  if (cc.includes("no-store") || cc.includes("private") || cc.includes("no-cache")) {
    return false;
  }
  return true;
};

const isKvStorableHtmlResponse = (resp) => {
  if (resp.status !== 200 || !isCacheableOriginResponse(resp)) {
    return false;
  }
  const ct = (resp.headers.get("content-type") || "").toLowerCase();
  return ct.includes("text/html");
};

const serializeResponseForKv = async (resp, storedAtMs) => {
  const body = await resp.text();
  if (body.length > KV_MAX_BODY_BYTES) {
    return null;
  }
  const keepHeaders = [];
  resp.headers.forEach((value, key) => {
    const lower = key.toLowerCase();
    if (
      lower === "set-cookie" ||
      lower === "transfer-encoding" ||
      lower === "connection" ||
      lower === "content-encoding" ||
      lower === "content-length" ||
      lower === "x-awb-edge-cache" ||
      lower === "x-awb-revalidate" ||
      lower === "x-failover-triggered" ||
      lower === "warning"
    ) {
      return;
    }
    keepHeaders.push([key, value]);
  });
  return {
    status: resp.status,
    statusText: resp.statusText || "OK",
    headers: keepHeaders,
    body,
    storedAtMs,
  };
};

const buildResponseFromKvRecord = (
  record,
  method,
  servedBy,
  strategy,
  { cacheStatus, failoverTriggered, revalidating },
) => {
  const headers = new Headers(record.headers || []);
  headers.set("X-Served-By", servedBy);
  headers.set("X-LB-Strategy", strategy);
  headers.set("X-Failover-Triggered", failoverTriggered ? "true" : "false");
  headers.set("X-AWB-Edge-Cache", cacheStatus);
  if (revalidating) {
    headers.set("X-AWB-Revalidate", "background");
  }
  if (cacheStatus === "KV-STALE") {
    headers.set("Warning", '110 - "Response is Stale"');
    headers.set("Cache-Control", "public, max-age=30");
  }
  return new Response(method === "HEAD" ? null : record.body, {
    status: record.status || 200,
    statusText: record.statusText || "OK",
    headers,
  });
};

export default {
  async fetch(request, env, ctx) {
    const incomingUrl = new URL(request.url);
    const hostname = incomingUrl.hostname.toLowerCase();
    const parts = hostname.split(".").filter(Boolean);
    const baseDomain = (env.PUBLIC_BASE_DOMAIN || "").trim().toLowerCase();

    if (
      baseDomain &&
      hostname === `www.${baseDomain}` &&
      (request.method === "GET" || request.method === "HEAD") &&
      incomingUrl.pathname !== PURGE_ENDPOINT_PATH
    ) {
      const redirectUrl = new URL(
        incomingUrl.pathname + incomingUrl.search,
        `https://${baseDomain}`,
      );
      return new Response(null, {
        status: 301,
        headers: {
          Location: redirectUrl.toString(),
          "Cache-Control": "public, max-age=3600",
          "X-Served-By": "cloudflare-edge-redirect",
          "X-LB-Strategy": "canonical-apex-redirect",
          "X-Failover-Triggered": "false",
          "X-AWB-Edge-Cache": "REDIRECT",
        },
      });
    }

    const isRootHost = baseDomain
      ? hostname === baseDomain || hostname === `www.${baseDomain}`
      : parts.length <= 2 || parts[0] === "www";

    const subLabel = isRootHost
      ? ""
      : baseDomain && hostname.endsWith(`.${baseDomain}`)
        ? hostname.slice(0, -(baseDomain.length + 1))
        : (parts[0] || "");

    const canonicalHost = resolveCanonicalHost(hostname, isRootHost, baseDomain);
    const kvMirror =
      env && env.EDGE_MIRROR_KV && typeof env.EDGE_MIRROR_KV.get === "function"
        ? env.EDGE_MIRROR_KV
        : null;

    const forwardToOrigin = async (
      baseOrigin,
      originKind,
      timeoutMs = DIRECT_PROXY_TIMEOUT_MS,
      methodOverride = null,
      options = {},
    ) => {
      if (!baseOrigin) {
        throw new Error(`Missing origin configuration for ${originKind}`);
      }

      const effectiveMethod = methodOverride || request.method;
      const targetPath = options.pathname || incomingUrl.pathname;
      const targetSearch = options.search !== undefined ? options.search : incomingUrl.search;
      const targetUrl = new URL(targetPath + targetSearch, baseOrigin);

      const headers = new Headers(options.baseHeaders || request.headers);
      headers.delete("host");
      headers.delete("x-awb-origin-verify");
      if (options.acceptLanguage) {
        headers.set("Accept-Language", options.acceptLanguage);
      }
      headers.set("X-Forwarded-Host", options.forwardedHost || incomingUrl.host);
      headers.set("X-Portfolio-LB-Origin", originKind);
      if (env.ORIGIN_VERIFY_SECRET) {
        headers.set("X-AWB-Origin-Verify", env.ORIGIN_VERIFY_SECRET);
      }

      const upstreamReq = new Request(targetUrl.toString(), {
        method: effectiveMethod,
        headers,
        body:
          effectiveMethod === "GET" || effectiveMethod === "HEAD"
            ? undefined
            : request.body,
        redirect: "manual",
      });

      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), timeoutMs);
      try {
        return await fetch(upstreamReq, { signal: controller.signal });
      } finally {
        clearTimeout(timeoutId);
      }
    };

    const decorateResponse = (resp, servedBy, strategy, cacheStatus = "BYPASS") => {
      const headers = new Headers(resp.headers);
      headers.set("X-Served-By", servedBy);
      headers.set("X-LB-Strategy", strategy);
      headers.set("X-Failover-Triggered", "false");
      headers.set("X-AWB-Edge-Cache", cacheStatus);
      return new Response(resp.body, {
        status: resp.status,
        statusText: resp.statusText,
        headers,
      });
    };

    const buildErrorResponse = (err, servedBy, strategy) => {
      console.error("Origin proxy failure", {
        servedBy,
        strategy,
        detail: err instanceof Error ? err.message : String(err),
      });
      const isTimeout = err && err.name === "AbortError";
      const status = isTimeout ? 504 : 502;
      const body = JSON.stringify({
        error: isTimeout ? "origin_timeout" : "origin_unreachable",
        served_by: servedBy,
        strategy,
      });
      return new Response(body, {
        status,
        headers: {
          "Content-Type": "application/json; charset=UTF-8",
          "Cache-Control": "no-store",
          "Retry-After": "3",
          "X-Served-By": servedBy,
          "X-LB-Strategy": strategy,
          "X-Failover-Triggered": "false",
          "X-AWB-Edge-Cache": "BYPASS",
        },
      });
    };

    const buildStaleResponse = (
      staleResp,
      servedBy,
      strategy,
      { failoverTriggered, revalidating },
    ) => {
      const staleHeaders = new Headers(staleResp.headers);
      staleHeaders.set("X-Served-By", servedBy);
      staleHeaders.set("X-LB-Strategy", strategy);
      staleHeaders.set(
        "X-Failover-Triggered",
        failoverTriggered ? "true" : "false",
      );
      staleHeaders.set("X-AWB-Edge-Cache", "STALE");
      staleHeaders.set("Warning", '110 - "Response is Stale"');
      staleHeaders.set("Cache-Control", "public, max-age=30");
      if (revalidating) {
        staleHeaders.set("X-AWB-Revalidate", "background");
      }
      return new Response(request.method === "HEAD" ? null : staleResp.body, {
        status: staleResp.status,
        statusText: staleResp.statusText,
        headers: staleHeaders,
      });
    };

    const readKvMirror = async (kvKey) => {
      if (!kvMirror || !kvKey) {
        return null;
      }
      try {
        const raw = await kvMirror.get(kvKey, { type: "json" });
        if (raw && typeof raw === "object" && typeof raw.body === "string") {
          return raw;
        }
        return null;
      } catch (kvErr) {
        console.warn("Edge KV mirror read failed", kvErr);
        return null;
      }
    };

    const writeKvMirror = async (kvKey, respClone, existingRecord = null) => {
      if (!kvMirror || !kvKey || !isKvStorableHtmlResponse(respClone)) {
        return;
      }
      try {
        const nowMs = Date.now();
        const serialized = await serializeResponseForKv(respClone, nowMs);
        if (!serialized) {
          return;
        }
        // Protect Cloudflare KV free-tier write quota when HTML body has not changed recently
        if (
          existingRecord &&
          existingRecord.body === serialized.body &&
          typeof existingRecord.storedAtMs === "number" &&
          nowMs - existingRecord.storedAtMs < KV_REVALIDATE_AFTER_MS
        ) {
          return;
        }
        await kvMirror.put(kvKey, JSON.stringify(serialized), {
          expirationTtl: KV_MIRROR_TTL_SECONDS,
        });
      } catch (kvErr) {
        console.warn("Edge KV mirror write failed", kvErr);
      }
    };

    const deleteKvMirror = async (kvKey) => {
      if (!kvMirror || !kvKey) {
        return;
      }
      try {
        await kvMirror.delete(kvKey);
      } catch (kvErr) {
        console.warn("Edge KV mirror delete failed", kvErr);
      }
    };

    const shouldPurgeStaleResponse = (resp) =>
      (resp.headers.get("x-awb-maintenance") || "").toLowerCase() === "true" ||
      resp.status === 404 ||
      resp.status === 410;

    // Protected internal endpoint called by awb-backend when a site is published/edited/synced
    if (incomingUrl.pathname === PURGE_ENDPOINT_PATH) {
      if (request.method !== "POST") {
        return new Response(JSON.stringify({ error: "method_not_allowed" }), {
          status: 405,
          headers: { "Content-Type": "application/json; charset=UTF-8", "Cache-Control": "no-store" },
        });
      }
      const expectedSecret = (env.ORIGIN_VERIFY_SECRET || "").trim();
      const providedSecret = (request.headers.get("x-awb-origin-verify") || "").trim();
      if (!expectedSecret || !constantTimeEqual(providedSecret, expectedSecret)) {
        return new Response(JSON.stringify({ error: "forbidden" }), {
          status: 403,
          headers: { "Content-Type": "application/json; charset=UTF-8", "Cache-Control": "no-store" },
        });
      }

      let rawBody = {};
      try {
        const text = await request.text();
        if (text.trim()) {
          rawBody = JSON.parse(text);
        }
      } catch {
        rawBody = {};
      }
      const requestedPaths = Array.isArray(rawBody.paths) && rawBody.paths.length > 0
        ? rawBody.paths
            .map((p) => String(p || "").trim())
            .filter((p) => p.startsWith("/") && !p.includes(".."))
            .slice(0, 10)
        : ["/"];
      const shouldWarm = rawBody.warm !== false;
      const edgeCache =
        typeof caches !== "undefined" && caches && caches.default ? caches.default : null;

      const deleteOps = [];
      let deletedCount = 0;
      for (const path of requestedPaths) {
        const pathUrl = new URL(path, incomingUrl.origin);
        for (const lang of SUPPORTED_MIRROR_LOCALES) {
          const kvKey = buildKvMirrorKey(canonicalHost, pathUrl.pathname, lang);
          if (kvMirror) {
            deleteOps.push(deleteKvMirror(kvKey));
            deletedCount += 1;
          }
          if (edgeCache) {
            deleteOps.push(edgeCache.delete(buildEdgeCacheKey(pathUrl, request, lang)));
            deleteOps.push(edgeCache.delete(buildStaleCacheKey(pathUrl, request, lang)));
          }
        }
      }
      await Promise.allSettled(deleteOps);

      const warmPromise = shouldWarm && env.GCP_ORIGIN
        ? (async () => {
            const originStrategy = isRootHost ? "direct-root-origin" : "wildcard-subdomain";
            for (const path of requestedPaths) {
              const pathUrl = new URL(path, incomingUrl.origin);
              for (const lang of SUPPORTED_MIRROR_LOCALES) {
                try {
                  const freshResp = await forwardToOrigin(
                    env.GCP_ORIGIN,
                    "gcp-cloud-run",
                    DIRECT_PROXY_TIMEOUT_MS,
                    "GET",
                    {
                      pathname: pathUrl.pathname,
                      search: "",
                      baseHeaders: new Headers({ Accept: "text/html" }),
                      acceptLanguage: lang === "en" ? "en-US,en;q=0.9" : "es-ES,es;q=0.9",
                      forwardedHost: canonicalHost,
                    },
                  );
                  if (isCacheableOriginResponse(freshResp)) {
                    const decorated = decorateResponse(
                      freshResp,
                      "gcp-cloud-run",
                      originStrategy,
                      "MISS",
                    );
                    const warmPuts = [];
                    if (kvMirror && isKvStorableHtmlResponse(decorated)) {
                      warmPuts.push(
                        writeKvMirror(
                          buildKvMirrorKey(canonicalHost, pathUrl.pathname, lang),
                          decorated.clone(),
                        ),
                      );
                    }
                    if (edgeCache) {
                      const pKey = buildEdgeCacheKey(pathUrl, request, lang);
                      const sKey = buildStaleCacheKey(pathUrl, request, lang);
                      warmPuts.push(edgeCache.put(sKey, buildStaleCacheResponse(decorated.clone())));
                      warmPuts.push(edgeCache.put(pKey, decorated));
                    }
                    await Promise.allSettled(warmPuts);
                  }
                } catch (warmErr) {
                  console.warn("Edge warm-up after purge failed", { path, lang, warmErr });
                }
              }
            }
          })()
        : null;

      if (warmPromise) {
        if (ctx && typeof ctx.waitUntil === "function") {
          ctx.waitUntil(warmPromise);
        } else {
          await warmPromise;
        }
      }

      return new Response(
        JSON.stringify({
          purged: true,
          host: canonicalHost,
          paths: requestedPaths,
          kv_keys_deleted: deletedCount,
          warming: Boolean(warmPromise),
        }),
        {
          status: 200,
          headers: {
            "Content-Type": "application/json; charset=UTF-8",
            "Cache-Control": "no-store",
            "X-AWB-Edge-Cache": "PURGE",
          },
        },
      );
    }

    const tryServeStaleFallback = async (
      edgeCache,
      staleKey,
      kvKey,
      servedBy,
      strategy,
    ) => {
      if (edgeCache && staleKey) {
        try {
          const staleResp = await edgeCache.match(staleKey);
          if (staleResp) {
            return buildStaleResponse(staleResp, servedBy, strategy, {
              failoverTriggered: true,
              revalidating: false,
            });
          }
        } catch (staleErr) {
          console.warn("Edge stale cache lookup failed", staleErr);
        }
      }
      const kvRecord = await readKvMirror(kvKey);
      if (kvRecord) {
        return buildResponseFromKvRecord(kvRecord, request.method, servedBy, strategy, {
          cacheStatus: "KV-STALE",
          failoverTriggered: true,
          revalidating: false,
        });
      }
      return null;
    };

    const proxyDirect = async (baseOrigin, servedBy, strategy, cacheAllowed = false) => {
      const edgeCache =
        cacheAllowed && typeof caches !== "undefined" && caches && caches.default
          ? caches.default
          : null;
      const allowStale = isStaleEligiblePath(incomingUrl);
      const lang = parseNormalizedLocale(request.headers.get("accept-language"));
      const cacheKey = edgeCache ? buildEdgeCacheKey(incomingUrl, request, lang) : null;
      const staleKey = edgeCache && allowStale ? buildStaleCacheKey(incomingUrl, request, lang) : null;
      const kvKey =
        cacheAllowed && kvMirror && isKvMirrorEligiblePath(incomingUrl)
          ? buildKvMirrorKey(canonicalHost, incomingUrl.pathname, lang)
          : null;

      const storeOriginResponse = (
        respToStore,
        returnDecorated = true,
        existingKvRecord = null,
      ) => {
        const decorated = decorateResponse(respToStore, servedBy, strategy, "MISS");
        const puts = [];
        if (kvKey && isKvStorableHtmlResponse(decorated)) {
          puts.push(writeKvMirror(kvKey, decorated.clone(), existingKvRecord));
        }
        if (edgeCache && cacheKey) {
          if (staleKey && respToStore.status === 200) {
            puts.push(
              edgeCache.put(staleKey, buildStaleCacheResponse(decorated.clone())),
            );
          }
          puts.push(
            edgeCache.put(cacheKey, returnDecorated ? decorated.clone() : decorated),
          );
        }
        const putPromise = Promise.all(puts).catch((err) => {
          console.warn("Edge cache store failed", err);
        });
        return { decorated, putPromise };
      };

      const scheduleBackgroundRevalidate = (dedupKey, existingKvRecord = null) => {
        if (!ctx || typeof ctx.waitUntil !== "function" || inFlightRevalidations.has(dedupKey)) {
          return;
        }
        inFlightRevalidations.add(dedupKey);
        const revalidatePromise = (async () => {
          try {
            const freshResp = await forwardToOrigin(
              baseOrigin,
              servedBy,
              resolveProxyTimeoutMs(incomingUrl.pathname),
              "GET",
            );
            if (isCacheableOriginResponse(freshResp)) {
              const { putPromise } = storeOriginResponse(
                freshResp,
                false,
                existingKvRecord,
              );
              await putPromise;
            } else if (shouldPurgeStaleResponse(freshResp)) {
              const deletes = [];
              if (edgeCache && cacheKey) deletes.push(edgeCache.delete(cacheKey));
              if (edgeCache && staleKey) deletes.push(edgeCache.delete(staleKey));
              if (kvKey) deletes.push(deleteKvMirror(kvKey));
              await Promise.allSettled(deletes);
            } else {
              console.warn("Background SWR received non-cacheable origin response", {
                status: freshResp.status,
              });
            }
          } catch (revalidateErr) {
            console.warn("Background SWR origin refresh failed", revalidateErr);
          } finally {
            inFlightRevalidations.delete(dedupKey);
          }
        })();
        ctx.waitUntil(revalidatePromise);
      };

      // Tier 1: Local PoP cache (caches.default)
      if (edgeCache && cacheKey) {
        try {
          const cachedResp = await edgeCache.match(cacheKey);
          if (cachedResp) {
            const hitHeaders = new Headers(cachedResp.headers);
            hitHeaders.set("X-Served-By", servedBy);
            hitHeaders.set("X-LB-Strategy", strategy);
            hitHeaders.set("X-Failover-Triggered", "false");
            hitHeaders.set("X-AWB-Edge-Cache", "HIT");
            return new Response(request.method === "HEAD" ? null : cachedResp.body, {
              status: cachedResp.status,
              statusText: cachedResp.statusText,
              headers: hitHeaders,
            });
          }
        } catch (cacheErr) {
          console.warn("Edge cache lookup failed", cacheErr);
        }

        // Tier 1b: Local PoP stale cache with background SWR
        if (staleKey && ctx && typeof ctx.waitUntil === "function") {
          try {
            const staleResp = await edgeCache.match(staleKey);
            if (staleResp) {
              scheduleBackgroundRevalidate(cacheKey.url);
              return buildStaleResponse(staleResp, servedBy, strategy, {
                failoverTriggered: false,
                revalidating: true,
              });
            }
          } catch (staleLookupErr) {
            console.warn("Edge proactive stale lookup failed", staleLookupErr);
          }
        }
      }

      // Tier 2: Global Cloudflare KV Mirror (survives cold PoPs & low-traffic eviction -> 0 cold start)
      if (kvKey) {
        const kvRecord = await readKvMirror(kvKey);
        if (kvRecord) {
          const ageMs =
            typeof kvRecord.storedAtMs === "number"
              ? Math.max(0, Date.now() - kvRecord.storedAtMs)
              : KV_REVALIDATE_AFTER_MS + 1;
          const needsRefresh = ageMs >= KV_REVALIDATE_AFTER_MS;
          const canRevalidateBg = Boolean(ctx && typeof ctx.waitUntil === "function");
          const respFromKv = buildResponseFromKvRecord(
            kvRecord,
            request.method,
            servedBy,
            strategy,
            {
              cacheStatus: needsRefresh ? "KV-STALE" : "KV-HIT",
              failoverTriggered: false,
              revalidating: needsRefresh && canRevalidateBg,
            },
          );

          // Hydrate local PoP cache from fresh KV entry to save subsequent KV reads
          if (!needsRefresh && edgeCache && cacheKey && request.method === "GET") {
            const hydratePuts = [edgeCache.put(cacheKey, respFromKv.clone())];
            if (staleKey) {
              hydratePuts.push(
                edgeCache.put(staleKey, buildStaleCacheResponse(respFromKv.clone())),
              );
            }
            const hydratePromise = Promise.allSettled(hydratePuts);
            if (canRevalidateBg) {
              ctx.waitUntil(hydratePromise);
            } else {
              await hydratePromise;
            }
          }

          if (needsRefresh && canRevalidateBg) {
            scheduleBackgroundRevalidate(kvKey, kvRecord);
          }
          return respFromKv;
        }
      }

      // Tier 3: Origin fetch (Cloud Run)
      try {
        const resp = await forwardToOrigin(
          baseOrigin,
          servedBy,
          resolveProxyTimeoutMs(incomingUrl.pathname),
        );
        if (isCacheableOriginResponse(resp) && (edgeCache || kvKey)) {
          if (request.method === "GET") {
            const { decorated, putPromise } = storeOriginResponse(resp, true);
            if (ctx && typeof ctx.waitUntil === "function") {
              ctx.waitUntil(putPromise);
            } else {
              await putPromise;
            }
            return decorated;
          }
          return decorateResponse(resp, servedBy, strategy, "MISS");
        }
        if (
          resp.status >= 500 &&
          (resp.headers.get("x-awb-maintenance") || "").toLowerCase() !== "true"
        ) {
          const staleFallback = await tryServeStaleFallback(
            edgeCache,
            staleKey,
            kvKey,
            servedBy,
            strategy,
          );
          if (staleFallback) {
            return staleFallback;
          }
        }
        return decorateResponse(resp, servedBy, strategy, "BYPASS");
      } catch (err) {
        const staleFallback = await tryServeStaleFallback(
          edgeCache,
          staleKey,
          kvKey,
          servedBy,
          strategy,
        );
        if (staleFallback) {
          return staleFallback;
        }
        return buildErrorResponse(err, servedBy, strategy);
      }
    };

    const cacheAllowed = isPublicCacheableRequest(
      request,
      incomingUrl,
      isRootHost,
      subLabel,
    );

    if (!isRootHost) {
      if (subLabel === "studio") {
        return proxyDirect(
          env.ADMIN_PANEL_ORIGIN,
          "gcp-cloud-run-admin",
          "direct-edge-proxy",
          false,
        );
      }

      if (subLabel === "builder") {
        return proxyDirect(
          env.DEMO_PANEL_ORIGIN,
          "gcp-cloud-run-demo-isolated",
          "direct-edge-proxy",
          false,
        );
      }

      return proxyDirect(
        env.GCP_ORIGIN,
        "gcp-cloud-run",
        "wildcard-subdomain",
        cacheAllowed,
      );
    }

    return proxyDirect(
      env.GCP_ORIGIN,
      "gcp-cloud-run",
      "direct-root-origin",
      cacheAllowed,
    );
  },
};
