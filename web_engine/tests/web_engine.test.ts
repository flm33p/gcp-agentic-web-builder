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
  resolveMediaCdnUrl,
} from "../src/lib/api-client.ts";
import { pickLocalizedText, semaphoreLabel, t } from "../src/lib/i18n.ts";
import {
  buildSandboxSrcDoc,
  sanitizeSandboxAttributes,
} from "../src/lib/sandbox.ts";
import {
  ALL_STYLE_THEMES,
  buildReferoThemeStylesheet,
  designTokensToCssVars,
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

  const siteSpecProps = Object.keys(
    schema.components.schemas.SiteSpec.properties ?? {},
  );
  const sampleSpec: SiteSpec = FALLBACK_SITE_SPECS.portfolio;
  for (const prop of siteSpecProps) {
    assert.ok(prop in sampleSpec, `Missing SiteSpec property '${prop}'`);
  }
});

Deno.test("Multisite tenant resolution handles subdomains, paths, queries, and i18n", () => {
  const sub = resolveTenantFromRequest(
    "laptop-comparator.tudominio.com",
    "/",
    new URLSearchParams(),
    "en-US,en;q=0.9",
  );
  assert.equal(sub.siteId, "laptop-comparator");
  assert.equal(sub.source, "subdomain");
  assert.equal(sub.locale, "en");

  const localSub = resolveTenantFromRequest(
    "portfolio.localhost:4321",
    "/",
    new URLSearchParams("lang=es"),
  );
  assert.equal(localSub.siteId, "portfolio");
  assert.equal(localSub.source, "subdomain");
  assert.equal(localSub.locale, "es");

  const pathTenant = resolveTenantFromRequest(
    "localhost:4321",
    "/en/sites/ai-news",
    new URLSearchParams(),
  );
  assert.equal(pathTenant.siteId, "ai-news");
  assert.equal(pathTenant.source, "path");
  assert.equal(pathTenant.locale, "en");

  const hub = resolveTenantFromRequest(
    "www.tudominio.com",
    "/",
    new URLSearchParams(),
  );
  assert.equal(hub.siteId, null);
  assert.equal(hub.source, "hub");

  const cloudRunHost = resolveTenantFromRequest(
    "awb-web-engine-abc123-uc.a.run.app",
    "/",
    new URLSearchParams(),
  );
  assert.equal(cloudRunHost.siteId, null);
  assert.equal(cloudRunHost.source, "hub");

  const pagesDevHost = resolveTenantFromRequest(
    "awb-portfolio-edge.pages.dev",
    "/",
    new URLSearchParams(),
  );
  assert.equal(pagesDevHost.siteId, null);
  assert.equal(pagesDevHost.source, "hub");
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
  assert.ok(mediaUrl.startsWith("https://"));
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
