interface AssertHelper {
  ok(cond: unknown, msg?: string): asserts cond;
  equal<T>(actual: T, expected: T, msg?: string): void;
  deepEqual(actual: unknown, expected: unknown, msg?: string): void;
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
  deepEqual(actual: unknown, expected: unknown, msg?: string): void {
    const a = JSON.stringify(actual);
    const e = JSON.stringify(expected);
    if (a !== e) {
      throw new Error(msg ?? `Expected ${e}, got ${a}`);
    }
  },
};
import {
  DataPlaneClient,
  FALLBACK_COLLECTIONS,
  FALLBACK_SITE_SPECS,
  isProductionRuntime,
  resolveMediaCdnUrl,
  resolveMediaProxyUrl,
} from "../src/lib/api-client.ts";
import {
  collectAvailableTags,
  filterCatalogItems,
  normalizeCatalogCard,
} from "../src/lib/catalog-helpers.ts";
import {
  buildEvaluationPayloadText,
  buildInitialFieldValues,
  computeAverageNormalizedScore,
  formatCriterionLabel,
  formatOptionLabel,
} from "../src/lib/evaluator-helpers.ts";
import {
  buildBackendAuthHeaders,
  clearOidcTokenCache,
  proxyDataPlaneRequest,
} from "../src/lib/gcp-oidc.ts";
import {
  extractSlotIdsFromHtml,
  matchComponentsToSlots,
  parseHybridHtml,
  parseInlineStyle,
  sanitizeHybridHtml,
} from "../src/lib/hybrid-section.ts";
import { pickLocalizedText, semaphoreLabel, t } from "../src/lib/i18n.ts";
import {
  compileLatexToPdf,
  compileLatexToPdfFallback,
  validateClientLatexSafety,
} from "../src/lib/latex-wasm.ts";
import {
  isSafeMarkdownUrl,
  parseInlineMarkdown,
  parseMarkdownBlocks,
} from "../src/lib/markdown.ts";
import {
  buildSandboxSrcDoc,
  sanitizeSandboxAttributes,
} from "../src/lib/sandbox.ts";
import {
  ALL_STYLE_THEMES,
  buildReferoThemeStylesheet,
  contrastRatio,
  designTokensToCssVars,
  getSelectableStyles,
  resolveDesignTokens,
} from "../src/lib/styles-refero.ts";
import { resolveTenantFromRequest } from "../src/lib/tenant.ts";
import {
  crc32,
  exportSiteToZip,
  generateStaticSiteFiles,
} from "../src/lib/zip-exporter.ts";
import type { SiteSpec } from "../src/types/openapi.ts";

function parseZipEntries(zipBytes: Uint8Array): Map<string, Uint8Array> {
  const view = new DataView(
    zipBytes.buffer,
    zipBytes.byteOffset,
    zipBytes.byteLength,
  );
  const decoder = new TextDecoder();
  const entries = new Map<string, Uint8Array>();

  let cursor = 0;
  while (cursor + 30 <= zipBytes.length) {
    const sig = view.getUint32(cursor, true);
    if (sig !== 0x04034b50) break;
    const expectedCrc = view.getUint32(cursor + 14, true);
    const compSize = view.getUint32(cursor + 18, true);
    const nameLen = view.getUint16(cursor + 26, true);
    const extraLen = view.getUint16(cursor + 28, true);
    const nameStart = cursor + 30;
    const dataStart = nameStart + nameLen + extraLen;
    const name = decoder.decode(zipBytes.subarray(nameStart, nameStart + nameLen));
    const payload = zipBytes.subarray(dataStart, dataStart + compSize);
    assert.equal(
      crc32(payload),
      expectedCrc,
      `CRC-32 mismatch for ZIP entry ${name}`,
    );
    entries.set(name, payload);
    cursor = dataStart + compSize;
  }

  // Verify Central Directory and End of Central Directory signatures
  assert.equal(view.getUint32(cursor, true), 0x02014b50);
  const eocdOffset = zipBytes.length - 22;
  assert.equal(view.getUint32(eocdOffset, true), 0x06054b50);
  assert.equal(view.getUint16(eocdOffset + 10, true), entries.size);
  return entries;
}

Deno.test("OpenAPI 3.1 contract parity between backend/openapi.json and web_engine", async () => {
  const raw = await Deno.readTextFile("../backend/openapi.json");
  const schema = JSON.parse(raw) as {
    openapi: string;
    paths: Record<string, unknown>;
    components: { schemas: Record<string, { enum?: string[]; properties?: Record<string, unknown> }> };
  };

  assert.equal(schema.openapi, "3.1.0");
  assert.ok("/api/v1/sites/{site_id}/spec" in schema.paths);
  assert.ok("/api/v1/sites/{site_id}/collections/{name}" in schema.paths);
  assert.ok("/api/v1/sites/{site_id}/ai-action" in schema.paths);
  assert.ok("/api/v1/sites/resolve" in schema.paths);
  assert.ok("/api/v1/admin/sites/{site_id}/export.zip" in schema.paths);
  assert.ok(!("/api/v1/sites/{site_id}/export.zip" in schema.paths));

  const openApiThemes = schema.components.schemas.StyleTheme.enum ?? [];
  assert.deepEqual([...openApiThemes].sort(), [...ALL_STYLE_THEMES].sort());

  const deploymentTargets = schema.components.schemas.DeploymentTarget.enum ?? [];
  assert.deepEqual(deploymentTargets, ["gcp_primary", "hybrid_load_balanced"]);

  const siteSpecProps = Object.keys(
    schema.components.schemas.SiteSpec.properties ?? {},
  );
  const sampleSpec: SiteSpec = FALLBACK_SITE_SPECS.portfolio;
  for (const prop of siteSpecProps) {
    assert.ok(prop in sampleSpec, `Missing SiteSpec property '${prop}'`);
  }

  const resolveProps = Object.keys(
    schema.components.schemas.ResolveSiteResponse.properties ?? {},
  );
  for (const prop of [
    "found",
    "maintenance_mode",
    "is_root_portfolio",
    "reason",
    "site_id",
    "subdomain",
    "site_title",
    "site_spec",
  ]) {
    assert.ok(
      resolveProps.includes(prop),
      `Missing ResolveSiteResponse property '${prop}'`,
    );
  }
});

Deno.test("Multisite tenant resolution handles wildcard subdomains, studio/builder, root, paths, and i18n", () => {
  const sub = resolveTenantFromRequest(
    "mi-proyecto.flm33p.com",
    "/",
    new URLSearchParams(),
    "en-US,en;q=0.9",
    "flm33p.com",
  );
  assert.equal(sub.siteId, null);
  assert.equal(sub.subdomain, "mi-proyecto");
  assert.equal(sub.isRoot, false);
  assert.equal(sub.source, "subdomain");
  assert.equal(sub.locale, "en");

  const localSub = resolveTenantFromRequest(
    "portfolio.localhost:4321",
    "/",
    new URLSearchParams("lang=es"),
  );
  assert.equal(localSub.siteId, null);
  assert.equal(localSub.subdomain, "portfolio");
  assert.equal(localSub.isRoot, false);
  assert.equal(localSub.source, "subdomain");
  assert.equal(localSub.locale, "es");

  const pathTenant = resolveTenantFromRequest(
    "awb-web-engine-abc123-uc.a.run.app",
    "/en/sites/ai-news",
    new URLSearchParams(),
  );
  assert.equal(pathTenant.siteId, "ai-news");
  assert.equal(pathTenant.isRoot, false);
  assert.equal(pathTenant.source, "path");
  assert.equal(pathTenant.locale, "en");

  const queryTenant = resolveTenantFromRequest(
    "localhost:4321",
    "/",
    new URLSearchParams("site=demo-site"),
  );
  assert.equal(queryTenant.siteId, "demo-site");
  assert.equal(queryTenant.isRoot, false);
  assert.equal(queryTenant.source, "query");

  for (const rootHost of [
    "flm33p.com",
    "www.flm33p.com",
    "studio.flm33p.com",
    "builder.flm33p.com",
    "awb-web-engine-abc123-uc.a.run.app",
    "awb-portfolio-edge.pages.dev",
  ]) {
    const resolved = resolveTenantFromRequest(
      rootHost,
      "/",
      new URLSearchParams(),
      null,
      "flm33p.com",
    );
    assert.equal(resolved.siteId, null, `${rootHost} should have null siteId`);
    assert.equal(resolved.subdomain, null, `${rootHost} should have null subdomain`);
    assert.equal(resolved.isRoot, true, `${rootHost} should resolve as root`);
    assert.equal(resolved.source, "root", `${rootHost} should resolve source=root`);
  }
});

Deno.test("Styles Refero design tokens and CSS custom property generation", () => {
  const base = FALLBACK_SITE_SPECS.portfolio.design_tokens;
  for (const theme of ALL_STYLE_THEMES) {
    const resolved = resolveDesignTokens(base, theme);
    const vars = designTokensToCssVars(resolved);
    assert.equal(resolved.theme, theme);
    assert.ok(vars["--refero-primary"].startsWith("#"));
    assert.ok(vars["--refero-radius"].endsWith("px"));

    const css = buildReferoThemeStylesheet(resolved);
    assert.ok(css.includes("--refero-primary:"));
    assert.ok(css.includes(".refero-card"));
  }
  assert.equal(pickLocalizedText({ es: "Hola", en: "Hello" }, "en"), "Hello");
  assert.equal(t(null, "es", "semaphore_strong"), "Fuerte");
  assert.equal(semaphoreLabel("weak", "en"), "Weak");
});

Deno.test("Sandbox iframe strictly strips allow-same-origin and injects Refero CSP", () => {
  const attrs = sanitizeSandboxAttributes([
    "allow-scripts",
    "allow-same-origin",
    "allow-top-navigation",
  ]);
  assert.deepEqual(attrs, ["allow-scripts"]);

  const srcDoc = buildSandboxSrcDoc(
    {
      enabled: true,
      html_content: "<div>Widget HTML</div>",
      sandbox_attributes: ["allow-scripts", "allow-same-origin"],
    },
    FALLBACK_SITE_SPECS["repo-landing"].design_tokens,
  );
  assert.ok(srcDoc.includes("Content-Security-Policy"));
  assert.ok(srcDoc.includes("--refero-primary"));
  assert.ok(srcDoc.includes("<div>Widget HTML</div>"));
});

Deno.test("DataPlaneClient fetches SiteSpec, 0-token collections, and System 1/2 AI actions", async () => {
  const seenRequests: Array<{ url: string; method: string; body?: string }> = [];
  const mockFetch: typeof fetch = async (input, init) => {
    const url = typeof input === "string" ? input : input.toString();
    const method = init?.method ?? "GET";
    const body = typeof init?.body === "string" ? init.body : undefined;
    seenRequests.push({ url, method, body });

    if (url.endsWith("/api/v1/sites/portfolio/spec")) {
      return new Response(JSON.stringify(FALLBACK_SITE_SPECS.portfolio), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }
    if (url.includes("/api/v1/sites/portfolio/collections/projects")) {
      return new Response(
        JSON.stringify({
          site_id: "portfolio",
          collection_name: "projects",
          items: FALLBACK_COLLECTIONS.portfolio.projects,
          total: 3,
          tokens_consumed: 0,
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    }
    if (url.endsWith("/api/v1/sites/laptop-comparator/ai-action")) {
      return new Response(
        JSON.stringify({
          site_id: "laptop-comparator",
          widget_id: "system1-evaluator",
          engine_used: "DECISION_MODEL",
          provider_used: "gemini_decisions",
          model_used: "gemini-decision-1",
          cached: false,
          latency_ms: 82.5,
          input_tokens: 24,
          output_tokens: 0,
          decision_answers: {
            overall_tier: {
              question_id: "overall_tier",
              type: "score",
              winning_option: "2",
              noul_probability: null,
              expected_score: 1.9,
              normalized_score: 0.94,
              confidence: 0.94,
              semaphore: "strong",
              probabilities: [
                { option_id: "0", label: "Weak", probability: 0.01 },
                { option_id: "1", label: "Medium", probability: 0.05 },
                { option_id: "2", label: "Strong", probability: 0.94 },
              ],
            },
          },
          generated_text: null,
          records: null,
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    }
    return new Response("Not Found", { status: 404 });
  };

  const client = new DataPlaneClient({
    baseUrl: "https://api.example.test",
    allowFallback: false,
    fetchImpl: mockFetch,
  });

  const spec = await client.fetchSiteSpec("portfolio");
  assert.ok(spec);
  assert.equal(spec.site_id, "portfolio");

  const col = await client.fetchSiteCollection("portfolio", "projects", {
    tag: "gcp",
  });
  assert.equal(col.tokens_consumed, 0);
  assert.equal(col.items.length, 3);
  assert.ok(seenRequests[1].url.includes("tag=gcp"));

  const decision = await client.runVisitorAIAction("laptop-comparator", {
    widget_id: "system1-evaluator",
    locale: "es",
    input_text: "RTX 4070, 32GB RAM, OLED",
  });
  assert.equal(decision.engine_used, "DECISION_MODEL");
  assert.equal(decision.output_tokens, 0);
  assert.equal(decision.decision_answers?.overall_tier.semaphore, "strong");

  const mediaUrl = resolveMediaCdnUrl(
    FALLBACK_SITE_SPECS["repo-landing"].media_catalogue[0],
  );
  assert.equal(mediaUrl, "/api/sites/repo-landing/media/asset-demo-img");
  const externalMediaUrl = resolveMediaCdnUrl({
    asset_id: "ext-1",
    gcs_object_path: "sites/repo-landing/ext.webp",
    cdn_url: "https://cdn.example.com/ext.webp",
    mime_type: "image/webp",
    size_bytes: 1024,
    alt_text_es: "Ext",
    alt_text_en: "Ext",
  });
  assert.equal(externalMediaUrl, "https://cdn.example.com/ext.webp");
});

Deno.test("ZIP Exporter builds valid PKZIP archive with bilingual HTML, CSS, and collections", () => {
  const spec = FALLBACK_SITE_SPECS["repo-landing"];
  const collections = FALLBACK_COLLECTIONS["repo-landing"];
  const files = generateStaticSiteFiles(spec, collections, "https://api.tudominio.com");
  const zipBytes = exportSiteToZip(spec, collections, "https://api.tudominio.com");
  const entries = parseZipEntries(zipBytes);

  assert.equal(entries.size, files.length);
  for (const expectedPath of [
    "README.md",
    "package.json",
    "astro.config.mjs",
    "wrangler.toml",
    "styles/refero-theme.css",
    "data/site-spec.json",
    "data/collections/projects.json",
    "index.html",
    "es/index.html",
    "en/index.html",
  ]) {
    assert.ok(entries.has(expectedPath), `Missing ZIP entry: ${expectedPath}`);
  }

  const decoder = new TextDecoder();
  const rootHtml = decoder.decode(entries.get("index.html"));
  assert.ok(rootHtml.includes('data-refero-theme="terminal"'));
  assert.ok(rootHtml.includes("sandbox="));
  assert.ok(!rootHtml.includes("allow-same-origin"));

  const exportedSpec = JSON.parse(
    decoder.decode(entries.get("data/site-spec.json")),
  ) as SiteSpec;
  assert.equal(exportedSpec.site_id, "repo-landing");
});

Deno.test("Production mode disables fallback specs and returns maintenance states", async () => {
  assert.equal(isProductionRuntime({ NODE_ENV: "production" }), true);
  assert.equal(isProductionRuntime({ NODE_ENV: "development" }), false);
  assert.equal(isProductionRuntime({ NODE_ENV: "test" }), false);

  const clientUnassigned = new DataPlaneClient({
    baseUrl: "https://api.example.test",
    allowFallback: false,
    fetchImpl: async () =>
      new Response(
        JSON.stringify({
          found: false,
          maintenance_mode: true,
          is_root_portfolio: false,
          reason: "root_unassigned",
          site_id: null,
          subdomain: null,
          site_title: null,
          site_spec: null,
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      ),
  });
  const rootRes = await clientUnassigned.resolvePublicSite({ root: true });
  assert.equal(rootRes.found, false);
  assert.equal(rootRes.maintenance_mode, true);
  assert.equal(rootRes.reason, "root_unassigned");
  assert.equal(rootRes.site_spec, null);

  const clientNetworkError = new DataPlaneClient({
    baseUrl: "https://api.example.test",
    allowFallback: false,
    fetchImpl: async () => {
      throw new Error("Connection refused");
    },
  });
  const failedResolve = await clientNetworkError.resolvePublicSite({
    subdomain: "portfolio",
  });
  assert.equal(failedResolve.found, false);
  assert.equal(failedResolve.maintenance_mode, true);
  assert.equal(failedResolve.reason, "backend_unreachable");
  assert.equal(failedResolve.site_spec, null);
  assert.equal(await clientNetworkError.fetchSiteSpec("portfolio"), null);
  const emptyCol = await clientNetworkError.fetchSiteCollection("portfolio", "projects");
  assert.equal(emptyCol.items.length, 0);
});

Deno.test("Public security guardrails remove ZIP export and visitor BYOK from web_engine", async () => {
  let zipRouteExists = true;
  try {
    await Deno.readTextFile("src/pages/api/export/[site_id].zip.ts");
  } catch (err) {
    if (err instanceof Deno.errors.NotFound) {
      zipRouteExists = false;
    } else {
      throw err;
    }
  }
  assert.equal(zipRouteExists, false, "Public ZIP export route must be deleted");

  const healthzSrc = await Deno.readTextFile("src/pages/healthz.ts");
  assert.ok(healthzSrc.includes("web_engine"));

  const toolbarSrc = await Deno.readTextFile(
    "src/components/islands/ThemeLocaleToolbar.tsx",
  );
  assert.ok(!toolbarSrc.includes("exportSiteToZip"));
  assert.ok(!toolbarSrc.includes("export_zip"));

  const ragSrc = await Deno.readTextFile("src/components/islands/RagSynthesisBox.tsx");
  assert.ok(!ragSrc.toLowerCase().includes("byok"));

  const indexSrc = await Deno.readTextFile("src/pages/index.astro");
  assert.ok(!indexSrc.includes("FALLBACK_SITE_SPECS"));
  assert.ok(!indexSrc.includes("/api/export/"));
  assert.ok(indexSrc.includes("MaintenanceScreen"));
  assert.ok(indexSrc.includes("X-AWB-Maintenance"));
});

Deno.test("Cloudflare hybrid_lb Worker routes studio, builder, wildcard subdomains, and respects maintenance 503", async () => {
  const workerUrl = new URL(
    "../../infra/modules/cloudflare_edge/worker/hybrid_lb.js",
    import.meta.url,
  ).href;
  const workerMod = (await import(workerUrl)) as {
    default: {
      fetch: (request: Request, env: Record<string, string>) => Promise<Response>;
    };
  };

  const baseEnv: Record<string, string> = {
    PUBLIC_BASE_DOMAIN: "flm33p.com",
    GCP_ORIGIN: "https://awb-web-engine.run.app",
    ADMIN_PANEL_ORIGIN: "https://awb-admin-panel.run.app",
    DEMO_PANEL_ORIGIN: "https://awb-demo-admin-panel.run.app",
    CLOUDFLARE_PAGES_ORIGIN: "https://awb-portfolio-edge.pages.dev",
    PORTFOLIO_GCP_WEIGHT: "100",
  };

  const originalFetch = globalThis.fetch;
  try {
    const calls: Array<{ url: string; forwardedHost: string | null }> = [];
    globalThis.fetch = (async (input: RequestInfo | URL) => {
      const req = input instanceof Request ? input : new Request(input);
      calls.push({
        url: req.url,
        forwardedHost: req.headers.get("X-Forwarded-Host"),
      });

      if (req.url.startsWith(baseEnv.ADMIN_PANEL_ORIGIN)) {
        return new Response("studio-ok", { status: 200 });
      }
      if (req.url.startsWith(baseEnv.DEMO_PANEL_ORIGIN)) {
        return new Response("builder-ok", { status: 200 });
      }
      if (req.url.startsWith(baseEnv.CLOUDFLARE_PAGES_ORIGIN)) {
        if (req.url.includes("/pages-404")) {
          return new Response("Not Found", { status: 404 });
        }
        return new Response("pages-ok", { status: 200 });
      }
      if (req.headers.get("X-Forwarded-Host") === "flm33p.com" && req.url.includes("/maint")) {
        return new Response("maintenance", {
          status: 503,
          headers: { "X-AWB-Maintenance": "true" },
        });
      }
      if (req.headers.get("X-Forwarded-Host") === "flm33p.com" && req.url.includes("/crash")) {
        return new Response("bad-gateway", { status: 502 });
      }
      return new Response("gcp-ok", { status: 200 });
    }) as typeof fetch;

    const studioResp = await workerMod.default.fetch(
      new Request("https://studio.flm33p.com/"),
      baseEnv,
    );
    assert.equal(await studioResp.text(), "studio-ok");
    assert.equal(studioResp.headers.get("X-Served-By"), "gcp-cloud-run-admin");

    const builderResp = await workerMod.default.fetch(
      new Request("https://builder.flm33p.com/"),
      baseEnv,
    );
    assert.equal(await builderResp.text(), "builder-ok");
    assert.equal(builderResp.headers.get("X-Served-By"), "gcp-cloud-run-demo-isolated");

    const wildResp = await workerMod.default.fetch(
      new Request("https://mi-proyecto.flm33p.com/docs"),
      baseEnv,
    );
    assert.equal(await wildResp.text(), "gcp-ok");
    assert.equal(wildResp.headers.get("X-Served-By"), "gcp-cloud-run");
    assert.equal(wildResp.headers.get("X-LB-Strategy"), "wildcard-subdomain");
    const lastWildCall = calls[calls.length - 1];
    assert.equal(lastWildCall.url, "https://awb-web-engine.run.app/docs");
    assert.equal(lastWildCall.forwardedHost, "mi-proyecto.flm33p.com");

    // Intentional 503 maintenance from GCP must NOT fail over to stale Cloudflare Pages
    const maintResp = await workerMod.default.fetch(
      new Request("https://flm33p.com/maint"),
      baseEnv,
    );
    assert.equal(maintResp.status, 503);
    assert.equal(await maintResp.text(), "maintenance");
    assert.equal(maintResp.headers.get("X-Served-By"), "gcp-cloud-run");
    assert.equal(maintResp.headers.get("X-Failover-Triggered"), "false");

    // Real 502 outage from GCP MUST fail over to Cloudflare Pages
    const crashResp = await workerMod.default.fetch(
      new Request("https://flm33p.com/crash"),
      baseEnv,
    );
    assert.equal(crashResp.status, 200);
    assert.equal(await crashResp.text(), "pages-ok");
    assert.equal(crashResp.headers.get("X-Served-By"), "cloudflare-pages");
    assert.equal(crashResp.headers.get("X-Failover-Triggered"), "true");

    // Pages 404 when weighted to Pages MUST fail over to GCP
    const pages404Resp = await workerMod.default.fetch(
      new Request("https://www.flm33p.com/pages-404"),
      { ...baseEnv, PORTFOLIO_GCP_WEIGHT: "0" },
    );
    assert.equal(pages404Resp.status, 200);
    assert.equal(await pages404Resp.text(), "gcp-ok");
    assert.equal(pages404Resp.headers.get("X-Served-By"), "gcp-cloud-run");
    assert.equal(pages404Resp.headers.get("X-Failover-Triggered"), "true");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("Same-origin proxy routes and Cloud Run OIDC IAM headers work without exposing backend tokens", async () => {
  for (const routeFile of [
    "src/pages/api/sites/resolve.ts",
    "src/pages/api/sites/[site_id]/spec.ts",
    "src/pages/api/sites/[site_id]/collections/[name].ts",
    "src/pages/api/sites/[site_id]/ai-action.ts",
    "src/pages/api/sites/[site_id]/media/[asset_id].ts",
  ]) {
    const content = await Deno.readTextFile(routeFile);
    assert.ok(content.includes("proxyDataPlaneRequest"), `Missing proxyDataPlaneRequest in ${routeFile}`);
    assert.ok(content.includes("prerender = false"), `Missing prerender=false in ${routeFile}`);
  }

  // Same-origin DataPlaneClient (baseUrl: "") calls /api/sites/...
  const seenSameOriginUrls: string[] = [];
  const sameOriginClient = new DataPlaneClient({
    baseUrl: "",
    allowFallback: false,
    fetchImpl: async (input) => {
      seenSameOriginUrls.push(typeof input === "string" ? input : input.toString());
      return new Response(
        JSON.stringify({
          site_id: "portfolio",
          collection_name: "projects",
          items: [],
          total: 0,
          tokens_consumed: 0,
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      );
    },
  });
  await sameOriginClient.fetchSiteCollection("portfolio", "projects");
  assert.equal(seenSameOriginUrls[0], "/api/sites/portfolio/collections/projects");

  clearOidcTokenCache();
  const fakePayload = btoa(JSON.stringify({ exp: Math.floor(Date.now() / 1000) + 1800 }))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
  const fakeJwt = `eyJhbGciOiJSUzI1NiJ9.${fakePayload}.sig`;

  const capturedUpstream: Array<{ url: string; auth: string | null; clientIp: string | null }> = [];
  const mockFetch: typeof fetch = async (input, init) => {
    const url = typeof input === "string" ? input : input.toString();
    const headers = new Headers(init?.headers);
    if (url.includes("/computeMetadata/v1/instance/service-accounts/default/identity")) {
      assert.equal(headers.get("Metadata-Flavor"), "Google");
      return new Response(fakeJwt, { status: 200 });
    }
    capturedUpstream.push({
      url,
      auth: headers.get("Authorization"),
      clientIp: headers.get("CF-Connecting-IP"),
    });
    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  };

  const authHeaders = await buildBackendAuthHeaders("https://awb-backend-test.run.app", {
    envOverride: {
      GCP_USE_METADATA_AUTH: "true",
      GCP_METADATA_SERVER_URL: "http://metadata.test",
    },
    fetchImpl: mockFetch,
  });
  assert.equal(authHeaders.Authorization, `Bearer ${fakeJwt}`);

  const proxyResp = await proxyDataPlaneRequest(
    "/api/v1/sites/portfolio/ai-action",
    new Request("https://portfolio.flm33p.com/api/sites/portfolio/ai-action", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "CF-Connecting-IP": "198.51.100.10",
      },
      body: JSON.stringify({ widget_id: "rag-assistant", locale: "es", input_text: "hola" }),
    }),
    {
      envOverride: {
        BACKEND_API_URL: "https://awb-backend-test.run.app",
        GCP_USE_METADATA_AUTH: "true",
        GCP_METADATA_SERVER_URL: "http://metadata.test",
      },
      fetchImpl: mockFetch,
    },
  );
  assert.equal(proxyResp.status, 200);
  assert.equal(capturedUpstream[0].url, "https://awb-backend-test.run.app/api/v1/sites/portfolio/ai-action");
  assert.equal(capturedUpstream[0].auth, `Bearer ${fakeJwt}`);
  assert.equal(capturedUpstream[0].clientIp, "198.51.100.10");
});

Deno.test("Lote 3 removes offlinePreviewAction, window.print, direct browser URLs, and internal technical badges", async () => {
  const apiClientSrc = await Deno.readTextFile("src/lib/api-client.ts");
  assert.ok(!apiClientSrc.includes("offlinePreviewAction"));
  assert.ok(!apiClientSrc.includes("Vista previa offline"));

  const failingClient = new DataPlaneClient({
    baseUrl: "",
    allowFallback: true,
    fetchImpl: async () =>
      new Response(JSON.stringify({ detail: "Upstream error" }), { status: 502 }),
  });
  let threw = false;
  try {
    await failingClient.runVisitorAIAction("portfolio", {
      widget_id: "rag-assistant",
      locale: "es",
      input_text: "hola",
    });
  } catch (err) {
    threw = true;
    assert.ok(err instanceof Error && err.message.includes("Upstream error"));
  }
  assert.equal(threw, true, "runVisitorAIAction must throw real error without offline mock");

  for (const astroFile of ["src/pages/index.astro", "src/pages/sites/[site_id].astro"]) {
    const src = await Deno.readTextFile(astroFile);
    assert.ok(!src.includes("publicApiBaseUrl"), `${astroFile} must not pass publicApiBaseUrl to browser`);
    assert.ok(!src.includes("apiBaseUrl={"), `${astroFile} must use same-origin API routes`);
  }

  for (const islandFile of [
    "src/components/islands/SiteExperience.tsx",
    "src/components/islands/FilterableCardGrid.tsx",
    "src/components/islands/SemaphoreEvaluator.tsx",
    "src/components/islands/RagSynthesisBox.tsx",
    "src/components/islands/SandboxIframeBlock.tsx",
    "src/components/islands/MediaGalleryIsland.tsx",
  ]) {
    const src = await Deno.readTextFile(islandFile);
    assert.ok(!src.includes("zero_tokens_badge"), `Found zero_tokens_badge in ${islandFile}`);
    assert.ok(!src.includes("data_plane_isolated"), `Found data_plane_isolated in ${islandFile}`);
    assert.ok(!src.includes("sandbox_notice"), `Found sandbox_notice in ${islandFile}`);
    assert.ok(!src.includes("output_tokens="), `Found output_tokens= in ${islandFile}`);
    assert.ok(!src.includes("window.print"), `Found window.print in ${islandFile}`);
  }
});

Deno.test("Hybrid HTML parser extracts [data-awb-slot], sanitizes XSS/noise, and matches components without duplication", () => {
  const dirtyHtml = `
    <section id="sec-main" class="grid gap-6 md:grid-cols-2" style="background:var(--refero-surface);color:var(--refero-text)">
      <div class="space-y-2">
        <h2 onclick="alert(1)">Título Limpio</h2>
        <p>zero_tokens_badge 0 Tokens</p>
        <a href="javascript:alert(2)">Bad</a>
        <img src="/api/v1/sites/demo/media/a1" alt="Preview" />
      </div>
      <div class="rounded-xl" data-awb-slot="catalog"><span>placeholder</span></div>
      <script>alert("xss")</script>
      <iframe src="https://evil.test"></iframe>
    </section>
  `;
  const sanitized = sanitizeHybridHtml(dirtyHtml);
  assert.ok(!sanitized.includes("<script"));
  assert.ok(!sanitized.includes("<iframe"));
  assert.ok(!sanitized.includes("onclick"));
  assert.ok(!sanitized.includes("zero_tokens_badge"));
  assert.ok(sanitized.includes("/api/sites/demo/media/a1"));

  const slots = extractSlotIdsFromHtml(dirtyHtml);
  assert.deepEqual(slots, ["catalog"]);

  const ast = parseHybridHtml(dirtyHtml);
  assert.equal(ast.length, 1);

  const inlineStyle = parseInlineStyle("background-color: #111827; --refero-bg: #000000; color: expression(alert(1))");
  assert.equal(inlineStyle.backgroundColor, "#111827");
  assert.equal(inlineStyle["--refero-bg"], "#000000");
  assert.equal(inlineStyle.color, undefined);

  const sec = FALLBACK_SITE_SPECS.portfolio.pages[0].sections[0];
  const matched = matchComponentsToSlots(sec, ["catalog"]);
  assert.equal(matched.bySlot.catalog.length, 1);
  assert.equal(matched.unmatched.length, 0);
});

Deno.test("Dynamic custom styles enforce WCAG AA contrast and ThemeLocaleToolbar honors show_theme_selector", async () => {
  const baseSpec = FALLBACK_SITE_SPECS.portfolio;
  const customStyle = {
    style_id: "ocean-custom",
    name: "Ocean Custom",
    description: "Custom palette",
    is_builtin: false,
    base_preset: "bento" as const,
    primary_color: "#0284C7",
    accent_color: "#22D3EE",
    background_color: "#082F49",
    surface_color: "#0C4A6E",
    text_color: "#0A2540", // Deliberately poor contrast on dark bg to verify auto-fix
    muted_text_color: "#7DD3FC",
    active_bg_color: "#0EA5E9",
    active_text_color: "#082F49",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 14,
  };
  const selectable = getSelectableStyles({
    ...baseSpec,
    available_styles: [customStyle],
  });
  assert.ok(selectable.some((s) => s.style_id === "ocean-custom"));

  const resolved = resolveDesignTokens(
    baseSpec.design_tokens,
    "ocean-custom",
    selectable,
  );
  assert.equal(resolved.style_id, "ocean-custom");
  const vars = designTokensToCssVars(resolved);
  assert.ok(
    contrastRatio(vars["--refero-text"], vars["--refero-bg"]) >= 4.5,
    "Text on background must meet WCAG AA",
  );
  assert.ok(
    contrastRatio(vars["--refero-active-text"], vars["--refero-active-bg"]) >= 4.5,
    "Active text on active bg must meet WCAG AA",
  );

  const toolbarSrc = await Deno.readTextFile("src/components/islands/ThemeLocaleToolbar.tsx");
  assert.ok(toolbarSrc.includes("show_theme_selector"));
  assert.ok(toolbarSrc.includes("--refero-active-bg"));
  assert.ok(toolbarSrc.includes("--refero-active-text"));
});

Deno.test("SemaphoreEvaluator helpers format human labels, adaptive fields, and A/B averages", () => {
  const comp = FALLBACK_SITE_SPECS["laptop-comparator"].pages[0].sections[0].components[0];
  const binding = FALLBACK_SITE_SPECS["laptop-comparator"].inference_bindings[0];
  const fields = comp.evaluator_input_schema?.fields ?? [];

  const initial = buildInitialFieldValues(fields);
  assert.equal(initial.model_specs, "");
  assert.equal(initial.ram_gb, "");

  const payload = buildEvaluationPayloadText(
    fields,
    { model_specs: "RTX 4070 + Ryzen 9", ram_gb: "32" },
    "",
    "es",
  );
  assert.ok(payload.inputText.includes("RTX 4070 + Ryzen 9"));
  assert.equal(payload.structuredInputs.ram_gb, 32);

  assert.equal(
    formatCriterionLabel("is_ml_ready", binding.decision_questions[0], "es"),
    "Preparado para IA / ML local",
  );
  assert.equal(
    formatCriterionLabel("unknown_snake_case_id", undefined, "en"),
    "Unknown Snake Case Id",
  );

  const noulYes = formatOptionLabel(
    { option_id: "true", label: null, probability: 0.9 },
    binding.decision_questions[0],
    "es",
  );
  assert.ok(noulYes.startsWith("Sí"));

  const avg = computeAverageNormalizedScore({
    a: {
      question_id: "a",
      type: "score",
      winning_option: "2",
      noul_probability: null,
      expected_score: 1.8,
      normalized_score: 0.8,
      confidence: 0.8,
      semaphore: "strong",
      probabilities: [],
    },
    b: {
      question_id: "b",
      type: "noul",
      winning_option: "true",
      noul_probability: 0.6,
      expected_score: null,
      normalized_score: 0.6,
      confidence: 0.6,
      semaphore: "medium",
      probabilities: [],
    },
  });
  assert.equal(Math.round(avg * 100), 70);
});

Deno.test("Markdown parser and LaTeX WASM->PDF compiler validate safety and generate valid PDF bytes", async () => {
  const md = "# Informe Técnico\n\nTexto con **negrita** y [enlace](https://example.com) y [malo](javascript:alert(1)).\n\n- Punto uno\n- Punto dos\n\n| Col A | Col B |\n| --- | --- |\n| 1 | 2 |";
  const blocks = parseMarkdownBlocks(md);
  assert.equal(blocks[0].kind, "heading");
  assert.equal(blocks[2].kind, "list");
  assert.equal(blocks[3].kind, "table");

  const inline = parseInlineMarkdown("Ver [ok](https://example.com) y [xss](javascript:alert(1))");
  assert.equal(inline.filter((t) => t.kind === "link").length, 1);
  assert.equal(isSafeMarkdownUrl("javascript:alert(1)"), false);
  assert.equal(isSafeMarkdownUrl("https://example.com"), true);

  const unsafeTex = "\\documentclass{article}\n\\begin{document}\n\\write18{id}\n\\end{document}";
  assert.equal(validateClientLatexSafety(unsafeTex).safe, false);

  const safeTex = `\\documentclass{article}
\\title{Currículum Técnico}
\\author{Ana López}
\\begin{document}
\\maketitle
\\section{Experiencia}
\\begin{itemize}
  \\item Arquitectura serverless en Google Cloud con \\textbf{FastAPI} y Astro.
\\end{itemize}
\\end{document}`;
  assert.equal(validateClientLatexSafety(safeTex).safe, true);

  const pdfBytes = compileLatexToPdfFallback(safeTex);
  const pdfText = new TextDecoder().decode(pdfBytes);
  assert.ok(pdfText.startsWith("%PDF-1.4"));
  assert.ok(pdfText.includes("xref"));
  assert.ok(pdfText.includes("%%EOF"));

  const compiled = await compileLatexToPdf(safeTex);
  assert.equal(compiled.engine, "browser_pdf_fallback");
  assert.ok(compiled.pdfBytes.length > 100);
});

Deno.test("Catalog helpers resolve /api/sites media proxy, support 1-field items, and filter stably", () => {
  const spec: SiteSpec = {
    ...FALLBACK_SITE_SPECS["repo-landing"],
    media_catalogue: [
      {
        asset_id: "img-1",
        gcs_object_path: "sites/repo-landing/img-1.webp",
        cdn_url: "https://storage.googleapis.com/private-bucket/img-1.webp",
        mime_type: "image/webp",
        size_bytes: 2048,
        alt_text_es: "Captura",
        alt_text_en: "Screenshot",
      },
      {
        asset_id: "vid-1",
        gcs_object_path: "sites/repo-landing/vid-1.mp4",
        cdn_url: "/api/v1/sites/repo-landing/media/vid-1",
        mime_type: "video/mp4",
        size_bytes: 8192,
        alt_text_es: "Demo",
        alt_text_en: "Demo",
      },
    ],
  };

  const proxyUrl = resolveMediaProxyUrl("repo-landing", spec.media_catalogue[0]);
  assert.equal(proxyUrl, "/api/sites/repo-landing/media/img-1");

  const videoOnlyCard = normalizeCatalogCard(
    {
      item_id: "only-media",
      media_asset_ids: ["img-1", "vid-1"],
      attributes: { ram: "32GB" },
    },
    spec,
    "repo-landing",
    "es",
  );
  assert.equal(videoOnlyCard.title, null);
  assert.equal(videoOnlyCard.summary, null);
  assert.equal(videoOnlyCard.media.length, 2);
  assert.equal(videoOnlyCard.media[0].src, "/api/sites/repo-landing/media/img-1");
  assert.equal(videoOnlyCard.media[1].src, "/api/sites/repo-landing/media/vid-1");
  assert.equal(videoOnlyCard.media[1].isVideo, true);
  assert.equal(videoOnlyCard.attributes[0].value, "32GB");

  const items = FALLBACK_COLLECTIONS.portfolio.projects;
  const tags = collectAvailableTags(items);
  assert.ok(tags.includes("gcp"));
  assert.equal(filterCatalogItems(items, { tag: "gcp" }).length, 1);
  assert.equal(filterCatalogItems(items, { searchTerm: "Signed URL" }).length, 1);
});

Deno.test("Lote 5 E2E: Astro SSR proxy routes and Admin OIDC proxy enforce zero static tokens", async () => {
  const ssrRoutes = [
    "src/pages/api/sites/resolve.ts",
    "src/pages/api/sites/[site_id]/spec.ts",
    "src/pages/api/sites/[site_id]/ai-action.ts",
    "src/pages/api/sites/[site_id]/collections/[name].ts",
    "src/pages/api/sites/[site_id]/media/[asset_id].ts",
  ];
  for (const routePath of ssrRoutes) {
    const routeSrc = await Deno.readTextFile(routePath);
    assert.ok(
      routeSrc.includes("proxyDataPlaneRequest"),
      `${routePath} must proxy via OIDC proxyDataPlaneRequest`,
    );
  }

  const adminProxySrc = await Deno.readTextFile("../admin_panel/proxy/server.mjs");
  assert.ok(adminProxySrc.includes("same-origin-allow-popups"));
  assert.ok(adminProxySrc.includes("demo_isolated"));
  assert.ok(adminProxySrc.includes("JwksCache"));
  assert.ok(!adminProxySrc.includes("MCP_ADMIN_TOKEN"));
});
