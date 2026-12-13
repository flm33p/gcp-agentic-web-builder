/**
 * $0/month Multi-Cloud Edge Router (Cloudflare Worker)
 * - Root `<domain>` & `www.<domain>`: direct proxy to `GCP_ORIGIN` (Cloud Run `awb-web-engine`).
 * - `studio.<domain>`: proxies to Private Admin Panel Cloud Run with proper Host header.
 * - `builder.<domain>`: proxies to Isolated Demo Panel Cloud Run with proper Host header.
 * - `*.<domain>`: dynamic wildcard proxy to `GCP_ORIGIN` forwarding `X-Forwarded-Host`.
 * - Public GET/HEAD responses with `Cache-Control: public` are cached at Cloudflare Edge (`caches.default`).
 */
const DIRECT_PROXY_TIMEOUT_MS = 20000;
const AI_ACTION_PROXY_TIMEOUT_MS = 95000;
const STALE_CACHE_MAX_AGE_SECONDS = 86400;
const inFlightRevalidations = new Set();

const isStaleEligiblePath = (incomingUrl) =>
  !incomingUrl.pathname.includes("/media/");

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
    path === "/healthz"
  ) {
    return false;
  }
  if (request.headers.has("authorization") || request.headers.has("cookie")) {
    return false;
  }
  return true;
};

const buildEdgeCacheKey = (incomingUrl, request) => {
  const cacheUrl = new URL(incomingUrl.toString());
  if (!cacheUrl.pathname.includes("/media/")) {
    cacheUrl.searchParams.set(
      "__awb_lang",
      parseNormalizedLocale(request.headers.get("accept-language")),
    );
  }
  return new Request(cacheUrl.toString(), { method: "GET" });
};

const buildStaleCacheKey = (incomingUrl, request) => {
  const primaryReq = buildEdgeCacheKey(incomingUrl, request);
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

export default {
  async fetch(request, env, ctx) {
    const incomingUrl = new URL(request.url);
    const hostname = incomingUrl.hostname.toLowerCase();
    const parts = hostname.split(".").filter(Boolean);
    const baseDomain = (env.PUBLIC_BASE_DOMAIN || "").trim().toLowerCase();

    const isRootHost = baseDomain
      ? hostname === baseDomain || hostname === `www.${baseDomain}`
      : parts.length <= 2 || parts[0] === "www";

    const subLabel = isRootHost
      ? ""
      : baseDomain && hostname.endsWith(`.${baseDomain}`)
        ? hostname.slice(0, -(baseDomain.length + 1))
        : (parts[0] || "");

    const forwardToOrigin = async (
      baseOrigin,
      originKind,
      timeoutMs = DIRECT_PROXY_TIMEOUT_MS,
      methodOverride = null,
    ) => {
      if (!baseOrigin) {
        throw new Error(`Missing origin configuration for ${originKind}`);
      }

      const effectiveMethod = methodOverride || request.method;
      const targetUrl = new URL(
        incomingUrl.pathname + incomingUrl.search,
        baseOrigin,
      );

      const headers = new Headers(request.headers);
      headers.delete("host");
      headers.delete("x-awb-origin-verify");
      headers.set("X-Forwarded-Host", incomingUrl.host);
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

    const tryServeStaleFallback = async (
      edgeCache,
      staleKey,
      servedBy,
      strategy,
    ) => {
      if (!edgeCache || !staleKey) {
        return null;
      }
      try {
        const staleResp = await edgeCache.match(staleKey);
        if (!staleResp) {
          return null;
        }
        return buildStaleResponse(staleResp, servedBy, strategy, {
          failoverTriggered: true,
          revalidating: false,
        });
      } catch (staleErr) {
        console.warn("Edge stale cache lookup failed", staleErr);
        return null;
      }
    };

    const shouldPurgeStaleResponse = (resp) =>
      (resp.headers.get("x-awb-maintenance") || "").toLowerCase() === "true" ||
      resp.status === 404 ||
      resp.status === 410;

    const proxyDirect = async (baseOrigin, servedBy, strategy, cacheAllowed = false) => {
      const edgeCache =
        cacheAllowed && typeof caches !== "undefined" && caches && caches.default
          ? caches.default
          : null;
      const allowStale = isStaleEligiblePath(incomingUrl);
      const cacheKey = edgeCache ? buildEdgeCacheKey(incomingUrl, request) : null;
      const staleKey = edgeCache && allowStale ? buildStaleCacheKey(incomingUrl, request) : null;

      const storeOriginResponse = (respToStore, returnDecorated = true) => {
        const decorated = decorateResponse(respToStore, servedBy, strategy, "MISS");
        const puts = [];
        if (staleKey && respToStore.status === 200) {
          puts.push(
            edgeCache.put(staleKey, buildStaleCacheResponse(decorated.clone())),
          );
        }
        puts.push(
          edgeCache.put(cacheKey, returnDecorated ? decorated.clone() : decorated),
        );
        const putPromise = Promise.all(puts).catch((err) => {
          console.warn("Edge cache store failed", err);
        });
        return { decorated, putPromise };
      };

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

        if (staleKey && ctx && typeof ctx.waitUntil === "function") {
          try {
            const staleResp = await edgeCache.match(staleKey);
            if (staleResp) {
              if (!inFlightRevalidations.has(cacheKey.url)) {
                inFlightRevalidations.add(cacheKey.url);
                const revalidatePromise = (async () => {
                  try {
                    const freshResp = await forwardToOrigin(
                      baseOrigin,
                      servedBy,
                      resolveProxyTimeoutMs(incomingUrl.pathname),
                      "GET",
                    );
                    if (isCacheableOriginResponse(freshResp)) {
                      const { putPromise } = storeOriginResponse(freshResp, false);
                      await putPromise;
                    } else if (shouldPurgeStaleResponse(freshResp)) {
                      await Promise.all([
                        edgeCache.delete(cacheKey),
                        edgeCache.delete(staleKey),
                      ]);
                    } else {
                      console.warn("Background SWR received non-cacheable origin response", {
                        status: freshResp.status,
                      });
                    }
                  } catch (revalidateErr) {
                    console.warn("Background SWR origin refresh failed", revalidateErr);
                  } finally {
                    inFlightRevalidations.delete(cacheKey.url);
                  }
                })();
                ctx.waitUntil(revalidatePromise);
              }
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

      try {
        const resp = await forwardToOrigin(
          baseOrigin,
          servedBy,
          resolveProxyTimeoutMs(incomingUrl.pathname),
        );
        if (edgeCache && cacheKey && isCacheableOriginResponse(resp)) {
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
          edgeCache &&
          staleKey &&
          (resp.headers.get("x-awb-maintenance") || "").toLowerCase() !== "true"
        ) {
          const staleFallback = await tryServeStaleFallback(
            edgeCache,
            staleKey,
            servedBy,
            strategy,
          );
          if (staleFallback) {
            return staleFallback;
          }
        }
        return decorateResponse(resp, servedBy, strategy, "BYPASS");
      } catch (err) {
        if (edgeCache && staleKey) {
          const staleFallback = await tryServeStaleFallback(
            edgeCache,
            staleKey,
            servedBy,
            strategy,
          );
          if (staleFallback) {
            return staleFallback;
          }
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
