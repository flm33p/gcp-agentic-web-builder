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
  DataPlaneHttpError,
  FALLBACK_COLLECTIONS,
  FALLBACK_SITE_SPECS,
  formatAIActionError,
  isProductionRuntime,
  resolveMediaProxyUrl,
  sanitizePublicAIActionPayload,
  sanitizePublicAIActionResponse,
  sanitizePublicAIActionSseStream,
} from "../src/lib/api-client.ts";
import { pickLocalizedText, semaphoreLabel, t } from "../src/lib/i18n.ts";
import {
  buildSandboxSrcDoc,
  sanitizeSandboxAttributes,
} from "../src/lib/sandbox.ts";
import {
  ALL_STYLE_THEMES,
  buildDesignTokensStylesheet,
  buildEarlyThemePayload,
  designTokensToCssVars,
  getSelectableStyles,
  resolveDesignTokens,
  resolveStyleById,
  resolveSystemStyleId,
  SELF_HOSTED_FONTS,
} from "../src/lib/design-tokens.ts";
import {
  collectAvailableCategories,
  collectAvailableTags,
  filterCatalogItems,
  formatCatalogLinkLabel,
  normalizeCatalogCard,
  shouldShowCatalogDetailButton,
} from "../src/lib/catalog-helpers.ts";
import {
  buildEvaluationPayloadText,
  computeAverageNormalizedScore,
  getSelectOptionLabel,
  getSelectOptions,
  resolveComparisonWinner,
  resolveVerdictOption,
} from "../src/lib/evaluator-helpers.ts";
import {
  compileLatexToPdf,
  compileLatexToPdfFallback,
  extractCleanLatex,
  looksLikeLatexDocument,
  validateClientLatexSafety,
} from "../src/lib/latex-wasm.ts";
import { buildSiteSeoMeta, findHeroPreloadImageHref } from "../src/lib/seo.ts";
import {
  isSafeMarkdownUrl,
  parseInlineMarkdown,
  parseMarkdownBlocks,
} from "../src/lib/markdown.ts";
import {
  buildSiteFaviconDataUri,
  buildSiteFaviconSvg,
  extractSiteInitials,
  pickContrastingInk,
} from "../src/lib/favicon.ts";
import { resolveTenantFromRequest } from "../src/lib/tenant.ts";
import type { SiteSpec } from "../src/types/openapi.ts";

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

Deno.test("Design tokens and CSS custom property generation across 9 themes", () => {
  const base = FALLBACK_SITE_SPECS.portfolio.design_tokens;
  for (const theme of ALL_STYLE_THEMES) {
    const resolved = resolveDesignTokens(base, theme);
    const vars = designTokensToCssVars(resolved);
    assert.equal(resolved.theme, theme);
    assert.ok(vars["--awb-primary"].startsWith("#"));
    assert.ok(vars["--awb-radius"].endsWith("px"));

    const css = buildDesignTokensStylesheet(resolved);
    assert.ok(css.includes("--awb-primary:"));
    assert.ok(css.includes(".awb-card"));
  }
  const resolvedStyle = resolveStyleById(
    FALLBACK_SITE_SPECS.portfolio.design_tokens,
    getSelectableStyles(FALLBACK_SITE_SPECS.portfolio),
    "obsidian",
  );
  assert.equal(resolvedStyle.theme, "obsidian");
  assert.equal(pickLocalizedText({ es: "Hola", en: "Hello" }, "en"), "Hello");
  assert.equal(t(null, "es", "semaphore_strong"), "Fuerte");
  assert.equal(semaphoreLabel("weak", "en"), "Weak");
});

Deno.test("Sandbox iframe strictly strips allow-same-origin and injects Design Tokens CSP", () => {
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
  assert.ok(srcDoc.includes("--awb-primary"));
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
  assert.ok(!ragSrc.includes("window.print"));

  const indexSrc = await Deno.readTextFile("src/pages/index.astro");
  const ssrLoaderSrc = await Deno.readTextFile("src/lib/ssr-site-loader.ts");
  assert.ok(!indexSrc.includes("FALLBACK_SITE_SPECS"));
  assert.ok(!indexSrc.includes("/api/export/"));
  assert.ok(indexSrc.includes("MaintenanceScreen"));
  assert.ok(ssrLoaderSrc.includes("X-AWB-Maintenance"));
});

Deno.test("Evaluator helpers serialize structured fields and compute averages cleanly", () => {
  const payload = buildEvaluationPayloadText(
    [
      {
        field_id: "gpu",
        field_type: "text",
        label_es: "GPU",
        label_en: "GPU",
        placeholder_es: "RTX 4070",
        placeholder_en: "RTX 4070",
        required: true,
        options: [],
      },
      {
        field_id: "ram_gb",
        field_type: "number",
        label_es: "RAM",
        label_en: "RAM",
        placeholder_es: "32",
        placeholder_en: "32",
        required: true,
        options: [],
        unit: "GB",
      },
      {
        field_id: "oled",
        field_type: "boolean",
        label_es: "Pantalla OLED",
        label_en: "OLED Display",
        placeholder_es: "",
        placeholder_en: "",
        required: false,
        options: [],
      },
    ],
    { gpu: "RTX 4080", ram_gb: 32, oled: true },
    "Notas extra",
    "es",
  );
  assert.ok(payload.inputText.includes("RTX 4080"));
  assert.ok(payload.inputText.includes("32 GB"));
  assert.equal(payload.structuredInputs.ram_gb, 32);
  assert.equal(payload.structuredInputs.oled, true);

  const avg = computeAverageNormalizedScore({
    a: {
      question_id: "a",
      type: "score",
      winning_option: "2",
      noul_probability: null,
      expected_score: 1.8,
      normalized_score: 0.8,
      confidence: 0.85,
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
  assert.equal(inline.filter((tok) => tok.kind === "link").length, 1);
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

Deno.test("LaTeX PDF compiler faithfully renders moderncv banking/classic/casual with inline formatting and 3-arg cvitem", async () => {
  const moderncvTex = `\\documentclass[11pt,a4paper,sans]{moderncv}
\\moderncvstyle{banking}
\\moderncvcolor{blue}
\\usepackage[utf8]{inputenc}
\\usepackage[scale=0.85]{geometry}
\\name{Alex}{Rivera}
\\title{Ingeniero de Software y Cloud}
\\address{Madrid, España}{}{}
\\phone[mobile]{+34 600 00 00 00}
\\email{alex.rivera@example.com}
\\social[linkedin]{alexrivera}
\\begin{document}
\\makecvtitle
\\section{Habilidades Técnicas}
\\cvitem{IA}{Machine Learning Operations (MLOps).}
\\cvitem{Idiomas}{\\textbf{Español} (Nativo) | \\textbf{Inglés} (B2)}
\\section{Educación}
\\cvitem{2018-2026}{Grado en Ingeniería Informática}{Universidad Ejemplo}
\\section{Experiencia}
\\cventry{2025--2026}{Cloud Engineer}{Empresa Demo}{Madrid}{}{Despliegue en \\textit{Cloud Run} y Kubernetes.}
\\end{document}`;

  assert.equal(validateClientLatexSafety(moderncvTex).safe, true);
  const compiled = await compileLatexToPdf(moderncvTex);
  assert.equal(compiled.engine, "browser_pdf_fallback");
  const pdfText = new TextDecoder().decode(compiled.pdfBytes);
  assert.ok(pdfText.startsWith("%PDF-1.4"));
  assert.ok(pdfText.includes("/F2"));
  assert.ok(pdfText.includes("/F3"));
  assert.ok(pdfText.includes("Alex Rivera"));
  assert.ok(pdfText.includes("alex.rivera@example.com"));
  assert.ok(pdfText.includes("IA:"));
  assert.ok(pdfText.includes("Universidad Ejemplo"));

  // Verify classic & casual styles also produce valid multi-column PDFs without error
  for (const style of ["classic", "casual"] as const) {
    const styledTex = moderncvTex.replace("\\moderncvstyle{banking}", `\\moderncvstyle{${style}}`);
    const out = compileLatexToPdfFallback(styledTex);
    const outText = new TextDecoder().decode(out);
    assert.ok(outText.startsWith("%PDF-1.4"));
    assert.ok(outText.includes("Alex Rivera"));
    assert.ok(outText.includes("%%EOF"));
  }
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

Deno.test("Cloudflare hybrid_lb Worker routes studio, builder, wildcard, root, injects origin verify, and preserves 503", async () => {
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
    ORIGIN_VERIFY_SECRET: "edge-shared-secret-123",
  };

  const originalFetch = globalThis.fetch;
  try {
    const calls: Array<{
      url: string;
      forwardedHost: string | null;
      originVerify: string | null;
    }> = [];
    globalThis.fetch = (async (input: RequestInfo | URL) => {
      const req = input instanceof Request ? input : new Request(input);
      calls.push({
        url: req.url,
        forwardedHost: req.headers.get("X-Forwarded-Host"),
        originVerify: req.headers.get("X-AWB-Origin-Verify"),
      });

      if (req.url.startsWith(baseEnv.ADMIN_PANEL_ORIGIN)) {
        return new Response("studio-ok", { status: 200 });
      }
      if (req.url.startsWith(baseEnv.DEMO_PANEL_ORIGIN)) {
        return new Response("builder-ok", { status: 200 });
      }
      if (req.headers.get("X-Forwarded-Host") === "flm33p.com" && req.url.includes("/maint")) {
        return new Response("maintenance", {
          status: 503,
          headers: { "X-AWB-Maintenance": "true" },
        });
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
      new Request("https://mi-proyecto.flm33p.com/docs", {
        headers: { "X-AWB-Origin-Verify": "spoofed-secret" },
      }),
      baseEnv,
    );
    assert.equal(await wildResp.text(), "gcp-ok");
    assert.equal(wildResp.headers.get("X-Served-By"), "gcp-cloud-run");
    assert.equal(wildResp.headers.get("X-LB-Strategy"), "wildcard-subdomain");
    const lastWildCall = calls[calls.length - 1];
    assert.equal(lastWildCall.url, "https://awb-web-engine.run.app/docs");
    assert.equal(lastWildCall.forwardedHost, "mi-proyecto.flm33p.com");
    assert.equal(lastWildCall.originVerify, "edge-shared-secret-123");

    const rootResp = await workerMod.default.fetch(
      new Request("https://flm33p.com/"),
      baseEnv,
    );
    assert.equal(await rootResp.text(), "gcp-ok");
    assert.equal(rootResp.headers.get("X-Served-By"), "gcp-cloud-run");
    assert.equal(rootResp.headers.get("X-LB-Strategy"), "direct-root-origin");
    assert.equal(rootResp.headers.get("X-Failover-Triggered"), "false");

    const wwwResp = await workerMod.default.fetch(
      new Request("https://www.flm33p.com/"),
      baseEnv,
    );
    assert.equal(wwwResp.status, 301);
    assert.equal(wwwResp.headers.get("Location"), "https://flm33p.com/");
    assert.equal(wwwResp.headers.get("X-Served-By"), "cloudflare-edge-redirect");
    assert.equal(wwwResp.headers.get("X-LB-Strategy"), "canonical-apex-redirect");
    assert.equal(wwwResp.headers.get("X-AWB-Edge-Cache"), "REDIRECT");

    const maintResp = await workerMod.default.fetch(
      new Request("https://flm33p.com/maint"),
      baseEnv,
    );
    assert.equal(maintResp.status, 503);
    assert.equal(await maintResp.text(), "maintenance");
    assert.equal(maintResp.headers.get("X-Served-By"), "gcp-cloud-run");
    assert.equal(maintResp.headers.get("X-Failover-Triggered"), "false");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("Catalog helpers accept relative proxy media_url, hide internal fields, and resolve link_url", () => {
  const spec: SiteSpec = {
    ...FALLBACK_SITE_SPECS["repo-landing"],
    media_catalogue: [
      {
        asset_id: "a1b2",
        gcs_object_path: "sites/mascotas/media/a1b2-doggy.png",
        cdn_url: "/api/sites/mascotas/media/a1b2",
        mime_type: "image/png",
        size_bytes: 2048,
        alt_text_es: "Doggy",
        alt_text_en: "Doggy",
      },
    ],
  };

  const card = normalizeCatalogCard(
    {
      id: "doggy-1",
      section_id: "cat-1",
      title: "Doggy",
      summary: "Perfil",
      media_asset_ids: ["a1b2"],
      media_url: "/api/sites/mascotas/media/a1b2",
      media_type: "image/png",
      link_url: "https://example.com/doggy",
    },
    spec,
    "mascotas",
    "es",
  );
  assert.equal(card.media.length, 1);
  assert.equal(card.media[0].src, "/api/sites/mascotas/media/a1b2");
  assert.equal(card.url, "https://example.com/doggy");
  assert.equal(
    card.attributes.some((a) => ["section_id", "media_type", "link_url"].includes(a.key)),
    false,
  );

  const relativeOnly = normalizeCatalogCard(
    {
      id: "fiz-1",
      title: "Fiz",
      media_url: "/api/v1/sites/mascotas/media/fiz999",
      media_type: "image/webp",
    },
    spec,
    "mascotas",
    "es",
  );
  assert.equal(relativeOnly.media.length, 1);
  assert.equal(relativeOnly.media[0].src, "/api/sites/mascotas/media/fiz999");
});

Deno.test("ThemeLocaleToolbar renders compact header style and locale controls without floating popover", async () => {
  const toolbarSrc = await Deno.readTextFile(
    "src/components/islands/ThemeLocaleToolbar.tsx",
  );
  assert.ok(toolbarSrc.includes("compact?: boolean"));
  assert.ok(toolbarSrc.includes('aria-haspopup="menu"'));
  assert.ok(toolbarSrc.includes("function StyleSwatch"));
  assert.ok(!toolbarSrc.includes("linear-gradient(135deg"));
  assert.ok(toolbarSrc.includes("awb-thin-scroll"));
  assert.ok(!toolbarSrc.includes("floatingPopover"));
  assert.ok(!toolbarSrc.includes("fixed bottom-3"));
  assert.ok(!toolbarSrc.includes(") : (\n        <div />\n      )}"));

  const expSrc = await Deno.readTextFile(
    "src/components/islands/SiteExperience.tsx",
  );
  assert.ok(expSrc.includes("{(showThemes || showLocales) && ("));
  assert.ok(expSrc.includes("compact"));
  assert.ok(!expSrc.includes("floatingPopover"));
});

Deno.test("getSelectableStyles respects selectable_style_ids and keeps active style", () => {
  const spec: SiteSpec = {
    ...FALLBACK_SITE_SPECS.portfolio,
    design_tokens: {
      ...FALLBACK_SITE_SPECS.portfolio.design_tokens,
      style_id: "bento",
    },
    selectable_style_ids: ["obsidian"],
  };
  const styles = getSelectableStyles(spec);
  const ids = styles.map((s) => s.style_id).sort();
  assert.deepEqual(ids, ["bento", "obsidian"]);
});

Deno.test("Catalog category + tag + search filtering combines filters cleanly", () => {
  const rawItems: Record<string, unknown>[] = [
    {
      item_id: "p1",
      title: "Proyecto A",
      category: "En desarrollo",
      tags: ["Flutter", "Python"],
    },
    {
      item_id: "p2",
      title: "Proyecto B",
      category: "Completado",
      tags: ["Python"],
    },
  ];
  assert.deepEqual(collectAvailableCategories(rawItems), [
    "Completado",
    "En desarrollo",
  ]);
  const combined = filterCatalogItems(rawItems, {
    category: "En desarrollo",
    tag: "Python",
  });
  assert.equal(combined.length, 1);
  assert.equal(combined[0].item_id, "p1");

  const card = normalizeCatalogCard(rawItems[0], FALLBACK_SITE_SPECS.portfolio, "portfolio", "es");
  assert.equal(card.category, "En desarrollo");
  assert.equal(card.attributes.some((a) => a.key === "category"), false);
});

Deno.test("resolveStyleById preserves theme-appropriate border colors across light and dark switches", () => {
  const brutalistBase = FALLBACK_SITE_SPECS["repo-landing"].design_tokens;
  const styles = getSelectableStyles(FALLBACK_SITE_SPECS.portfolio);

  const obsidian = resolveStyleById(brutalistBase, styles, "obsidian");
  assert.equal(obsidian.theme, "obsidian");
  assert.equal(obsidian.border_color, "#27272A");

  const terminal = resolveStyleById(brutalistBase, styles, "terminal");
  assert.equal(terminal.theme, "terminal");
  assert.equal(terminal.border_color, "rgba(34, 197, 94, 0.34)");

  const brutalist = resolveStyleById(brutalistBase, styles, "brutalist");
  assert.equal(brutalist.theme, "brutalist");
  assert.equal(brutalist.border_color, "#111827");
});

Deno.test("Catalog helpers localize translated item fields and sanitize raw screenshot alt text", () => {
  const spec: SiteSpec = {
    ...FALLBACK_SITE_SPECS.portfolio,
    media_catalogue: [
      {
        asset_id: "img-dog-1",
        gcs_object_path: "sites/pets/media/dog-1.png",
        cdn_url: "/api/sites/pets/media/img-dog-1",
        mime_type: "image/png",
        size_bytes: 2048,
        alt_text_es: "Captura de pantalla 2026-11-24 181234.png",
        alt_text_en: "Screenshot 2026-11-24.png",
      },
    ],
  };
  const items: Record<string, unknown>[] = [
    {
      item_id: "dog-1",
      title: "Doggy",
      category: "perro",
      summary: "Perfil de un perro",
      description: "Sociable y vacunado.",
      tags: ["azul", "verde"],
      media_asset_ids: ["img-dog-1"],
      translations: {
        en: {
          category: "Dog",
          summary: "Dog profile",
          description: "Friendly and vaccinated.",
        },
      },
    },
  ];

  const cardEs = normalizeCatalogCard(items[0], spec, "pets", "es");
  assert.equal(cardEs.title, "Doggy");
  assert.equal(cardEs.category, "perro");
  assert.equal(cardEs.summary, "Perfil de un perro");
  assert.deepEqual(cardEs.tags, ["azul", "verde"]);
  assert.equal(cardEs.media[0].alt, "Doggy");

  const cardEn = normalizeCatalogCard(items[0], spec, "pets", "en");
  assert.equal(cardEn.title, "Doggy");
  assert.equal(cardEn.category, "Dog");
  assert.equal(cardEn.summary, "Dog profile");
  assert.equal(cardEn.description, "Friendly and vaccinated.");
  assert.deepEqual(cardEn.tags, ["azul", "verde"]);

  assert.deepEqual(collectAvailableCategories(items, "en"), ["Dog"]);
  assert.equal(
    filterCatalogItems(items, { category: "Dog", locale: "en" }).length,
    1,
  );
});

Deno.test("Web engine theme pill, sticky nav, and modal contracts avoid ungenerated Tailwind opacity classes", async () => {
  const toolbarSrc = await Deno.readTextFile("src/components/islands/ThemeLocaleToolbar.tsx");
  const expSrc = await Deno.readTextFile("src/components/islands/SiteExperience.tsx");
  const gridSrc = await Deno.readTextFile("src/components/islands/FilterableCardGrid.tsx");

  assert.ok(!toolbarSrc.includes("bg-zinc-950/92"));
  assert.ok(expSrc.includes("awb-sticky-nav"));
  assert.ok(!expSrc.includes("bg-awb-bg/85"));
  assert.ok(!gridSrc.includes("bg-awb-surface/60"));
  assert.ok(gridSrc.includes('event.key === "Escape"'));
});

Deno.test("DataPlaneClient binds globalThis.fetch safely without Illegal invocation", async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = function (
    this: unknown,
    input: RequestInfo | URL,
    _init?: RequestInit,
  ): Promise<Response> {
    if (this !== globalThis) {
      throw new TypeError("Failed to execute 'fetch' on 'Window': Illegal invocation");
    }
    const url = typeof input === "string" ? input : input.toString();
    if (url.includes("/collections/")) {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            site_id: "demo",
            collection_name: "items",
            items: [],
            total: 0,
            tokens_consumed: 0,
          }),
          { status: 200, headers: { "Content-Type": "application/json" } },
        ),
      );
    }
    return Promise.resolve(
      new Response(
        JSON.stringify({
          site_id: "demo",
          widget_id: "eval-1",
          engine_used: "DECISION_MODEL",
          provider_used: "gemini_decisions",
          model_used: "gemini-decision-1",
          cached: false,
          latency_ms: 12,
          input_tokens: 10,
          output_tokens: 0,
          decision_answers: {},
          generated_text: null,
          records: null,
        }),
        { status: 200, headers: { "Content-Type": "application/json" } },
      ),
    );
  } as typeof fetch;

  try {
    const client = new DataPlaneClient({
      baseUrl: "https://api.example.test",
      allowFallback: false,
    });
    const col = await client.fetchSiteCollection("demo", "items");
    assert.equal(col.total, 0);
    const act = await client.runVisitorAIAction("demo", {
      widget_id: "eval-1",
      locale: "es",
      input_text: "test",
    });
    assert.equal(act.widget_id, "eval-1");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("Self-hosted fonts and legal i18n keys exist (points 1 & 2 only, shared footer modal trigger)", async () => {
  assert.ok(SELF_HOSTED_FONTS.length >= 12);
  for (const requiredFont of [
    "Inter",
    "Space Grotesk",
    "JetBrains Mono",
    "DM Sans",
    "Outfit",
    "Fira Code",
    "Playfair Display",
    "Lora",
    "IBM Plex Sans",
  ]) {
    assert.ok(
      SELF_HOSTED_FONTS.includes(requiredFont),
      `Missing self-hosted font '${requiredFont}'`,
    );
  }
  assert.ok(t(null, "es", "footer_legal_link").length > 0);
  assert.ok(t(null, "en", "footer_legal_link").length > 0);
  assert.ok(t(null, "es", "ai_inline_notice").length > 0);
  assert.ok(t(null, "en", "ai_inline_notice").length > 0);
  assert.ok(t(null, "es", "legal_telemetry_heading").startsWith("1."));
  assert.ok(t(null, "es", "legal_ai_heading").startsWith("2."));
  assert.ok(t(null, "en", "legal_telemetry_heading").startsWith("1."));
  assert.ok(t(null, "en", "legal_ai_heading").startsWith("2."));

  const siteExperienceSrc = await Deno.readTextFile(
    new URL("../src/components/islands/SiteExperience.tsx", import.meta.url),
  );
  assert.equal(siteExperienceSrc.includes('t(spec, locale, "footer_legal_link")'), true);

  const legalModalSrc = await Deno.readTextFile(
    new URL("../src/components/islands/LegalPrivacyModal.tsx", import.meta.url),
  );
  assert.equal(legalModalSrc.includes("legal_cookies_heading"), false);
  assert.equal(legalModalSrc.includes("legal_rights_heading"), false);
  assert.equal(legalModalSrc.includes("legal_owner_heading"), false);
  assert.ok(legalModalSrc.includes('t(spec, locale, "legal_telemetry_heading").replace('));

  const layoutAstro = await Deno.readTextFile(
    new URL("../src/layouts/SiteLayout.astro", import.meta.url),
  );
  assert.equal(layoutAstro.includes("fonts.googleapis.com"), false);
  assert.equal(layoutAstro.includes("fonts.gstatic.com"), false);
  assert.ok(layoutAstro.includes("fonts.css"));
});

Deno.test("Cloudflare hybrid_lb resolves extended timeout for ai-action and surfaces clear 504 message", async () => {
  const workerUrl = new URL(
    "../../infra/modules/cloudflare_edge/worker/hybrid_lb.js",
    import.meta.url,
  ).href;
  const workerMod = (await import(workerUrl)) as {
    resolveProxyTimeoutMs: (pathname: string) => number;
  };
  assert.equal(workerMod.resolveProxyTimeoutMs("/api/sites/ai-flagship-studio/ai-action"), 95000);
  assert.equal(workerMod.resolveProxyTimeoutMs("/api/v1/sites/demo/ai-action"), 95000);
  assert.equal(workerMod.resolveProxyTimeoutMs("/api/v1/admin/projects/run"), 95000);
  assert.equal(workerMod.resolveProxyTimeoutMs("/"), 20000);

  const originalFetch = globalThis.fetch;
  globalThis.fetch = (() =>
    Promise.resolve(
      new Response(
        JSON.stringify({
          error: "origin_timeout",
          served_by: "gcp-cloud-run",
          strategy: "wildcard-subdomain",
        }),
        { status: 504, headers: { "Content-Type": "application/json" } },
      ),
    )) as typeof fetch;

  try {
    const client = new DataPlaneClient({
      baseUrl: "https://api.example.test",
      allowFallback: false,
    });
    let errText = "";
    try {
      await client.runVisitorAIAction("demo", {
        widget_id: "rag-1",
        locale: "es",
        input_text: "test",
      });
    } catch (err) {
      errText = err instanceof Error ? err.message : String(err);
    }
    assert.ok(errText.includes("504"));
    assert.ok(errText.toLowerCase().includes("timed out"));
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("getSelectOptionLabel localizes options_es/options_en and SiteExperience deduplicates embedded footer", async () => {
  const field = {
    field_id: "budget",
    field_type: "select" as const,
    label_es: "Objetivo de presupuesto",
    label_en: "Budget target",
    placeholder_es: "",
    placeholder_en: "",
    required: false,
    options: ["$0/mes Free Tier", "Bajo consumo (<20€/mes)", "Escala empresarial"],
    options_es: ["$0/mes Free Tier", "Bajo consumo (<20€/mes)", "Escala empresarial"],
    options_en: ["$0/mo Free Tier", "Low cost (<€20/mo)", "Enterprise scale"],
  };
  assert.deepEqual(getSelectOptions(field), field.options);
  assert.equal(getSelectOptionLabel(field, field.options[1], 1, "es"), "Bajo consumo (<20€/mes)");
  assert.equal(getSelectOptionLabel(field, field.options[1], 1, "en"), "Low cost (<€20/mo)");

  const dualField = {
    ...field,
    options: ["Gratis | Free"],
    options_es: [],
    options_en: [],
  };
  assert.equal(getSelectOptionLabel(dualField, "Gratis | Free", 0, "en"), "Free");
  assert.equal(getSelectOptionLabel(dualField, "Gratis | Free", 0, "es"), "Gratis");

  const expSrc = await Deno.readTextFile("src/components/islands/SiteExperience.tsx");
  assert.ok(expSrc.includes("hasEmbeddedFooter"));
  assert.ok(expSrc.includes("document.title = pageTitle"));
  assert.ok(expSrc.includes('id="awb-mobile-nav"'));
});

Deno.test("sanitizePublicAIActionResponse strips internal provider/model/token telemetry from 200 JSON", async () => {
  const rawPayload = {
    site_id: "ai-flagship-studio",
    widget_id: "rag-copilot",
    engine_used: "GENERATIVE_RAG",
    provider_used: "byok_openai_compatible",
    model_used: "stepfun-ai/step-5-preview",
    cached: true,
    latency_ms: 0.0,
    input_tokens: 120,
    output_tokens: 45,
    decision_answers: null,
    global_score: null,
    rag_mode: "markdown_assistant",
    latex_source: null,
    generated_text: "Respuesta verificada",
    retrieved_sources: [{ url: "https://example.com", title: "Docs", mode: "url_fetch" }],
    web_enrichment_used: false,
  };
  const stripped = sanitizePublicAIActionPayload(rawPayload) as Record<string, unknown>;
  for (const hidden of [
    "provider_used",
    "model_used",
    "cached",
    "latency_ms",
    "input_tokens",
    "output_tokens",
  ]) {
    assert.equal(hidden in stripped, false);
  }
  assert.equal(stripped.generated_text, "Respuesta verificada");
  assert.equal(stripped.rag_mode, "markdown_assistant");

  const okResp = await sanitizePublicAIActionResponse(
    new Response(JSON.stringify(rawPayload), {
      status: 200,
      headers: { "Content-Type": "application/json", "Content-Length": "999" },
    }),
  );
  assert.equal(okResp.status, 200);
  assert.equal(okResp.headers.get("content-length"), null);
  const okBody = (await okResp.json()) as Record<string, unknown>;
  assert.equal("model_used" in okBody, false);
  assert.equal("provider_used" in okBody, false);
  assert.equal(okBody.generated_text, "Respuesta verificada");

  const errResp = await sanitizePublicAIActionResponse(
    new Response(JSON.stringify({ error: "rate_limited", detail: "Too many requests" }), {
      status: 429,
      headers: { "Content-Type": "application/json" },
    }),
  );
  assert.equal(errResp.status, 429);
  const errBody = (await errResp.json()) as Record<string, unknown>;
  assert.equal(errBody.error, "rate_limited");
});

Deno.test("Cloudflare hybrid_lb caches public GET responses via caches.default and bypasses studio/builder/POST/503", async () => {
  const workerUrl = new URL(
    "../../infra/modules/cloudflare_edge/worker/hybrid_lb.js",
    import.meta.url,
  ).href;
  const workerMod = (await import(workerUrl)) as {
    default: {
      fetch: (
        request: Request,
        env: Record<string, string>,
        ctx?: { waitUntil: (p: Promise<unknown>) => void },
      ) => Promise<Response>;
    };
  };

  const cacheStore = new Map<string, Response>();
  const originalFetch = globalThis.fetch;
  let originCalls = 0;

  const originalCachesDesc = Object.getOwnPropertyDescriptor(globalThis, "caches");
  Object.defineProperty(globalThis, "caches", {
    configurable: true,
    writable: true,
    value: {
      default: {
        match: async (req: Request) => {
          const hit = cacheStore.get(req.url);
          return hit ? hit.clone() : undefined;
        },
        put: async (req: Request, resp: Response) => {
          cacheStore.set(req.url, resp.clone());
        },
      },
    },
  });

  globalThis.fetch = (async (input: RequestInfo | URL) => {
    originCalls += 1;
    const url = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
    if (url.includes("/maintenance")) {
      return new Response("Maintenance", {
        status: 503,
        headers: {
          "Content-Type": "text/html",
          "Cache-Control": "no-store",
          "X-AWB-Maintenance": "true",
        },
      });
    }
    return new Response(`<html>origin-${originCalls}</html>`, {
      status: 200,
      headers: {
        "Content-Type": "text/html",
        "Cache-Control": "public, max-age=60, s-maxage=300",
      },
    });
  }) as typeof fetch;

  const env: Record<string, string> = {
    PUBLIC_BASE_DOMAIN: "flm33p.com",
    GCP_ORIGIN: "https://awb-web-engine.run.app",
    ADMIN_PANEL_ORIGIN: "https://awb-admin-panel.run.app",
    DEMO_PANEL_ORIGIN: "https://awb-demo-admin-panel.run.app",
  };

  try {
    const r1 = await workerMod.default.fetch(
      new Request("https://flm33p.com/", { headers: { "Accept-Language": "es-ES,es;q=0.9" } }),
      env,
    );
    assert.equal(r1.status, 200);
    assert.equal(r1.headers.get("X-AWB-Edge-Cache"), "MISS");
    assert.equal(originCalls, 1);

    // Same normalized locale hits cache without calling origin
    const r2 = await workerMod.default.fetch(
      new Request("https://flm33p.com/", { headers: { "Accept-Language": "es-MX,es;q=0.8" } }),
      env,
    );
    assert.equal(r2.status, 200);
    assert.equal(r2.headers.get("X-AWB-Edge-Cache"), "HIT");
    assert.equal(originCalls, 1);

    // Different locale ('en') misses and caches separately
    const r3 = await workerMod.default.fetch(
      new Request("https://flm33p.com/", { headers: { "Accept-Language": "en-US,en;q=0.9" } }),
      env,
    );
    assert.equal(r3.headers.get("X-AWB-Edge-Cache"), "MISS");
    assert.equal(originCalls, 2);

    // Admin studio., Demo builder., POST ai-action, and 503 maintenance always BYPASS cache
    const rStudio = await workerMod.default.fetch(new Request("https://studio.flm33p.com/"), env);
    assert.equal(rStudio.headers.get("X-AWB-Edge-Cache"), "BYPASS");

    const rPost = await workerMod.default.fetch(
      new Request("https://flm33p.com/api/sites/s1/ai-action", { method: "POST" }),
      env,
    );
    assert.equal(rPost.headers.get("X-AWB-Edge-Cache"), "BYPASS");

    const rMaint = await workerMod.default.fetch(new Request("https://flm33p.com/maintenance"), env);
    assert.equal(rMaint.status, 503);
    assert.equal(rMaint.headers.get("X-AWB-Edge-Cache"), "BYPASS");
  } finally {
    globalThis.fetch = originalFetch;
    if (originalCachesDesc) {
      Object.defineProperty(globalThis, "caches", originalCachesDesc);
    } else {
      // @ts-expect-error restore missing caches
      delete globalThis.caches;
    }
  }
});

Deno.test("SemaphoreEvaluator helpers normalize A/B winner and pick matching verdict option", () => {
  assert.equal(resolveComparisonWinner("A"), "a");
  assert.equal(resolveComparisonWinner("a"), "a");
  assert.equal(resolveComparisonWinner("B"), "b");
  assert.equal(resolveComparisonWinner("tie"), "tie");
  assert.equal(resolveComparisonWinner(null), null);

  const verdict = resolveVerdictOption({
    question_id: "veredicto_arquitectura",
    type: "choice",
    winning_option: "descartar",
    noul_probability: null,
    expected_score: null,
    normalized_score: 0.14,
    confidence: 0.67,
    semaphore: "weak",
    probabilities: [
      { option_id: "prod_ready", label: "Prototipo Sólido", probability: 0.12 },
      { option_id: "mvp_viable", label: "MVP Viable", probability: 0.21 },
      { option_id: "descartar", label: "Descartar", probability: 0.67 },
    ],
  });
  assert.equal(verdict?.option_id, "descartar");
  assert.equal(verdict?.label, "Descartar");
});

Deno.test("looksLikeLatexDocument and formatAIActionError handle refusals and localized 504/503", () => {
  assert.equal(
    looksLikeLatexDocument(
      "No puedo procesar esta solicitud porque incumple las políticas de seguridad del sitio.",
    ),
    false,
  );
  assert.equal(
    looksLikeLatexDocument("\\documentclass{article}\\begin{document}Hi\\end{document}"),
    true,
  );

  const timeoutErr = new DataPlaneHttpError("origin_gateway_timeout", 504, "origin_timeout");
  const msgEs = formatAIActionError(timeoutErr, null, "es");
  const msgEn = formatAIActionError(timeoutErr, null, "en");
  assert.ok(msgEs.includes("tardó demasiado"));
  assert.ok(msgEn.includes("took too long"));

  const unavailErr = new DataPlaneHttpError("provider_unavailable", 503, "provider_unavailable");
  assert.ok(formatAIActionError(unavailErr, null, "es").includes("no está disponible"));
});

Deno.test("awb-free-blocks.css keeps editorial sections frameless and scopes showcase title centering to hero", async () => {
  const freeBlocksCss = await Deno.readTextFile(
    new URL("../src/styles/awb-free-blocks.css", import.meta.url),
  );
  const tokensCss = await Deno.readTextFile(
    new URL("../src/styles/design-tokens.css", import.meta.url),
  );
  assert.ok(freeBlocksCss.includes(".awb-section-boxed"));
  assert.ok(freeBlocksCss.includes("[data-awb-theme=\"showcase\"] .awb-hero .awb-title"));
  assert.equal(
    /\[data-awb-theme="showcase"\]\s+\.awb-title\b/.test(freeBlocksCss),
    false,
  );
  assert.ok(freeBlocksCss.includes(".awb-prompt-card > .awb-badge"));
  assert.equal(
    /\[data-awb-theme="brutalist"\]\s+\.awb-hero\b/.test(tokensCss),
    false,
  );
});

Deno.test("React Bits registry defines 18 curated effects and /preview/fx route exists", async () => {
  const registrySrc = await Deno.readTextFile(
    new URL("../src/components/reactbits/registry.tsx", import.meta.url),
  );
  const previewAstro = await Deno.readTextFile(
    new URL("../src/pages/preview/fx.astro", import.meta.url),
  );
  const freeBlocksCss = await Deno.readTextFile(
    new URL("../src/styles/awb-free-blocks.css", import.meta.url),
  );
  const expectedIds = [
    "blur-text",
    "split-text",
    "shiny-text",
    "gradient-text",
    "count-up",
    "decrypted-text",
    "glitch-text",
    "rotating-text",
    "spotlight-card",
    "tilted-card",
    "animated-content",
    "glare-hover",
    "star-border",
    "magnet",
    "aurora",
    "dot-grid",
    "squares",
    "particles",
  ];
  for (const id of expectedIds) {
    assert.ok(registrySrc.includes(`id: "${id}"`), `Missing React Bits effect: ${id}`);
  }
  assert.ok(registrySrc.includes("resolvePreviewEffect"));
  assert.ok(previewAstro.includes("FxPreviewStage"));
  assert.ok(previewAstro.includes("Cache-Control"));
  assert.ok(freeBlocksCss.includes(".awb-fx-spotlight-card"));
  assert.ok(freeBlocksCss.includes("prefers-reduced-motion: reduce"));
});

Deno.test("resolveDesignTokens handles nullish baseTokens for /preview/fx SSR across all themes", () => {
  const defaultTokens = resolveDesignTokens(undefined, undefined);
  assert.equal(defaultTokens.theme, "bento");
  assert.equal(defaultTokens.primary_color, "#2563EB");
  assert.equal(defaultTokens.custom_design_md, null);
  assert.deepEqual(defaultTokens.custom_css_vars, {});

  const minimalFromNull = resolveDesignTokens(null, "minimal");
  assert.equal(minimalFromNull.theme, "minimal");
  assert.equal(minimalFromNull.style_id, "minimal");
  assert.equal(minimalFromNull.primary_color, "#18181B");
  assert.equal(minimalFromNull.custom_design_md, null);
  assert.deepEqual(minimalFromNull.custom_css_vars, {});

  for (const theme of ALL_STYLE_THEMES) {
    const tokens = resolveDesignTokens(undefined, theme);
    assert.equal(tokens.theme, theme);
    const vars = designTokensToCssVars(tokens);
    assert.ok(vars["--awb-primary"].length > 0);
    assert.ok(vars["--awb-accent"].length > 0);
  }
});

Deno.test("dynamic site favicon helpers extract initials, contrast ink, and safe SVG data URIs", () => {
  assert.equal(extractSiteInitials("Francisco Pérez · AI Engineer"), "FP");
  assert.equal(extractSiteInitials("Francisco"), "F");
  assert.equal(extractSiteInitials("Álvaro García - Portfolio"), "ÁG");
  assert.equal(extractSiteInitials("  ---  "), "W");

  assert.equal(pickContrastingInk("#0B0F19"), "#FFFFFF");
  assert.equal(pickContrastingInk("#FFFFFF"), "#09090B");
  assert.equal(pickContrastingInk("#22C55E"), "#09090B");
  assert.equal(pickContrastingInk("#2563EB"), "#FFFFFF");

  for (const theme of ["minimal", "terminal", "bento", "brutalist"] as const) {
    const tokens = resolveDesignTokens(undefined, theme);
    const svg = buildSiteFaviconSvg("Francisco Pérez · Portfolio", tokens);
    assert.ok(svg.startsWith("<svg "));
    assert.ok(svg.includes(">FP</text>"));
    assert.ok(!svg.includes("⚡"));

    const uri = buildSiteFaviconDataUri("Francisco Pérez · Portfolio", tokens);
    assert.ok(uri.startsWith("data:image/svg+xml,"));
    assert.ok(!uri.includes("#"));
  }

  const maliciousTokens = {
    ...resolveDesignTokens(undefined, "bento"),
    primary_color: '" onload="alert(1)',
    accent_color: "<script>alert(1)</script>",
  };
  const safeSvg = buildSiteFaviconSvg('<img src=x onerror="alert(1)">', maliciousTokens);
  assert.ok(!safeSvg.includes("<script>"));
  assert.ok(!safeSvg.includes("onload="));
  assert.ok(safeSvg.includes('fill="#2563EB"'));
});

Deno.test("MaintenanceScreen uses clean visitor-facing copy, adaptive shell, and simple reload", async () => {
  const maintenanceSrc = await Deno.readTextFile(
    "src/components/islands/MaintenanceScreen.tsx",
  );
  const ssrLoaderSrc = await Deno.readTextFile("src/lib/ssr-site-loader.ts");
  const cssSrc = await Deno.readTextFile("src/styles/design-tokens.css");

  for (const reason of [
    "maintenance",
    "root_unassigned",
    "not_found",
    "backend_unreachable",
  ]) {
    assert.ok(
      maintenanceSrc.includes(`${reason}:`),
      `Expected reason copy for '${reason}'`,
    );
  }

  assert.ok(maintenanceSrc.includes("window.location.reload()"));
  assert.ok(maintenanceSrc.includes("awb-maintenance-shell"));
  assert.ok(cssSrc.includes("prefers-color-scheme: dark"));

  for (const forbidden of [
    "Cloud Run",
    "Firestore",
    "Data Plane",
    "HTTP 503",
    "/api/sites/resolve",
    "AI Web & Portfolio Engine",
    "Orbital",
    "Studio",
  ]) {
    assert.ok(
      !maintenanceSrc.includes(forbidden),
      `MaintenanceScreen should not expose internal jargon '${forbidden}'`,
    );
  }

  assert.ok(!ssrLoaderSrc.includes("· 503"));
  assert.ok(ssrLoaderSrc.includes("response.status = 503"));
  assert.ok(ssrLoaderSrc.includes("X-AWB-Maintenance"));
});

Deno.test("extractCleanLatex extracts fenced and prose-wrapped LaTeX and preserves pure prose rejection", () => {
  const fencedWithProse =
    "Aquí tienes tu CV adaptado:\n\n```latex\n\\documentclass{article}\n\\begin{document}\nTerraform + GCP\n\\end{document}\n```\n\nSaludos.";
  const extracted = extractCleanLatex(fencedWithProse);
  assert.ok(extracted.startsWith("\\documentclass{article}"));
  assert.ok(extracted.endsWith("\\end{document}"));
  assert.equal(looksLikeLatexDocument(fencedWithProse), true);
  assert.equal(validateClientLatexSafety(extracted).safe, true);

  const unfencedWithProse =
    "Resumen previo:\n\\documentclass{article}\n\\begin{document}\nContenido\n\\end{document}\nNota final.";
  const extractedUnfenced = extractCleanLatex(unfencedWithProse);
  assert.ok(extractedUnfenced.startsWith("\\documentclass{article}"));
  assert.ok(extractedUnfenced.endsWith("\\end{document}"));

  const unclosedFence =
    "Inicio:\n```tex\n\\documentclass{article}\n\\begin{document}\nCorte por límite";
  const extractedUnclosed = extractCleanLatex(unclosedFence);
  assert.ok(extractedUnclosed.startsWith("\\documentclass{article}"));
  assert.equal(extractedUnclosed.includes("```"), false);

  const pureProse = "No dispongo de información suficiente para generar el CV.";
  assert.equal(looksLikeLatexDocument(pureProse), false);
});

Deno.test("parseMarkdownBlocks preserves line breaks when requested and detects unfenced ASCII/box diagrams", () => {
  const md = "1. Arquitectura:\nPrimera línea\nSegunda línea\n\n┌─────────┐\n│ Gateway │\n└─────────┘";
  const blocks = parseMarkdownBlocks(md, { preserveLineBreaks: true });
  const para = blocks.find((b) => b.kind === "paragraph");
  const code = blocks.find((b) => b.kind === "code");
  assert.ok(para && para.kind === "paragraph");
  assert.ok(para.text.includes("\n"));
  assert.ok(code && code.kind === "code");
  assert.ok(code.code.includes("┌─────────┐"));
});

Deno.test("buildSiteSeoMeta constructs canonical URL, locale, and selects image/* over PDF for og:image", () => {
  const spec: SiteSpec = {
    ...FALLBACK_SITE_SPECS.portfolio,
    media_catalogue: [
      {
        asset_id: "cv-pdf",
        gcs_object_path: "sites/portfolio/cv.pdf",
        cdn_url: "/api/sites/portfolio/media/cv-pdf",
        mime_type: "application/pdf",
        size_bytes: 1024,
        alt_text_es: "CV PDF",
        alt_text_en: "CV PDF",
      },
      {
        asset_id: "hero-img",
        gcs_object_path: "sites/portfolio/hero.png",
        cdn_url: "/api/sites/portfolio/media/hero-img",
        mime_type: "image/png",
        size_bytes: 4096,
        alt_text_es: "Hero",
        alt_text_en: "Hero",
      },
    ],
  };

  const seo = buildSiteSeoMeta({
    requestHost: "portfolio-flm33p.flm33p.com",
    forwardedProto: "https",
    pathname: "/",
    title: "Francisco Latorre — Cloud Engineer",
    description: "Portfolio técnico",
    locale: "es",
    spec,
  });
  assert.equal(seo.canonicalUrl, "https://portfolio-flm33p.flm33p.com/");
  assert.equal(seo.ogLocale, "es_ES");
  assert.equal(seo.ogSiteName, "Francisco Latorre");
  assert.equal(
    seo.ogImage,
    "https://portfolio-flm33p.flm33p.com/api/sites/portfolio/media/hero-img",
  );
  assert.equal(seo.twitterCard, "summary_large_image");

  const noImgSeo = buildSiteSeoMeta({
    requestHost: "localhost:4321",
    pathname: "/",
    title: "Demo",
    description: "Desc",
    locale: "en",
    spec: { ...spec, media_catalogue: [spec.media_catalogue[0]] },
  });
  assert.equal(noImgSeo.canonicalUrl, "http://localhost:4321/");
  assert.equal(noImgSeo.ogImage, null);
  assert.equal(noImgSeo.twitterCard, "summary");
});

Deno.test("findHeroPreloadImageHref only preloads the first block image (media or http)", () => {
  type SpecArg = Parameters<typeof findHeroPreloadImageHref>[0];
  const mkSpec = (blocks: unknown[]): SpecArg =>
    ({ pages: [{ blocks }] }) as unknown as SpecArg;
  const hero = {
    block_id: "hero",
    kind: "free_html",
    scoped_css: "",
    html_i18n: {
      es: '<img src="/api/sites/s1/media/a1" alt="Hero" loading="eager">',
      en: '<img src="https://cdn.example.com/hero.webp" alt="Hero">',
    },
  };
  assert.equal(findHeroPreloadImageHref(mkSpec([hero]), "es"), "/api/sites/s1/media/a1");
  assert.equal(
    findHeroPreloadImageHref(mkSpec([hero]), "en"),
    "https://cdn.example.com/hero.webp",
  );
  // Later blocks are never preloaded, and non-network srcs are ignored.
  const late = { ...hero, html_i18n: { es: '<img src="data:image/png;base64,AAAA">' } };
  assert.equal(findHeroPreloadImageHref(mkSpec([late, hero]), "es"), null);
  assert.equal(findHeroPreloadImageHref(null, "es"), null);
  assert.equal(findHeroPreloadImageHref(mkSpec([]), "es"), null);
});

Deno.test("buildSandboxSrcDoc avoids forcing transparent body background and injects auto-height script", () => {
  const srcDoc = buildSandboxSrcDoc(
    {
      enabled: true,
      html_content: "<style>body{background:#0f172a;color:#f8fafc;}</style><h1>Mapa</h1>",
      sandbox_attributes: ["allow-scripts"],
    },
    FALLBACK_SITE_SPECS.portfolio.design_tokens,
    { locale: "es", frameId: "frame-1" },
  );
  assert.ok(srcDoc.includes('<html lang="es"'));
  assert.equal(srcDoc.includes('style="padding:1rem;background:transparent;"'), false);
  assert.ok(srcDoc.includes("awb:sandbox-height"));
});

Deno.test("Responsive header, scroll-reveal failsafe, quick-view markdown, and OG layout contracts hold", async () => {
  const expSrc = await Deno.readTextFile("src/components/islands/SiteExperience.tsx");
  const toolbarSrc = await Deno.readTextFile("src/components/islands/ThemeLocaleToolbar.tsx");
  const enhancerSrc = await Deno.readTextFile("src/components/reactbits/useReactBitsEnhancer.ts");
  const gridSrc = await Deno.readTextFile("src/components/islands/FilterableCardGrid.tsx");
  const layoutSrc = await Deno.readTextFile("src/layouts/SiteLayout.astro");
  const cssSrc = await Deno.readTextFile("src/styles/awb-free-blocks.css");

  assert.ok(expSrc.includes("navBrandTitle"));
  assert.ok(expSrc.includes('aria-live="polite"'));
  assert.ok(expSrc.includes("lg:hidden"));
  assert.ok(toolbarSrc.includes("hidden sm:inline"));
  assert.ok(toolbarSrc.includes("max-w-[calc(100vw-1.5rem)]"));
  assert.ok(enhancerSrc.includes("isInOrAboveViewport"));
  assert.ok(enhancerSrc.includes("checkPending"));
  assert.ok(gridSrc.includes("MarkdownBlocksView"));
  assert.ok(layoutSrc.includes('property="og:title"'));
  assert.ok(layoutSrc.includes('name="twitter:card"'));
  assert.ok(cssSrc.includes(".awb-hero:has(.awb-hero-split)"));
  assert.ok(cssSrc.includes(".awb-bento-1-2 > :first-child:nth-last-child(2)"));
  assert.ok(cssSrc.includes('[data-awb-copy][data-awb-copied="true"]'));
});

Deno.test("sanitizePublicAIActionSseStream strips internal telemetry from done while preserving status/delta", async () => {
  const sseChunks = [
    'event: status\ndata: {"phase":"retrieving","reset":false}\n\n',
    'event: delta\ndata: {"text":"Hola "}\n\n',
    'event: delta\ndata: {"text":"mundo"}\n\n',
    `event: done\ndata: ${JSON.stringify({
      site_id: "demo",
      widget_id: "rag-1",
      engine_used: "GENERATIVE_RAG",
      provider_used: "byok_openai_compatible",
      model_used: "secret-model",
      cached: false,
      latency_ms: 321.5,
      input_tokens: 100,
      output_tokens: 50,
      rag_mode: "markdown_assistant",
      latex_source: null,
      generated_text: "Hola mundo",
      retrieved_sources: [],
      web_enrichment_used: false,
    })}\n\n`,
  ];

  const encoder = new TextEncoder();
  const stream = new ReadableStream<Uint8Array>({
    start(controller) {
      for (const chunk of sseChunks) {
        controller.enqueue(encoder.encode(chunk));
      }
      controller.close();
    },
  });

  const sanitizedResp = sanitizePublicAIActionSseStream(
    new Response(stream, {
      status: 200,
      headers: { "Content-Type": "text/event-stream; charset=utf-8" },
    }),
  );
  assert.ok(sanitizedResp.headers.get("content-type")?.includes("text/event-stream"));
  const bodyText = await sanitizedResp.text();
  assert.ok(bodyText.includes('event: status\ndata: {"phase":"retrieving","reset":false}'));
  assert.ok(bodyText.includes('event: delta\ndata: {"text":"Hola "}'));
  assert.equal(bodyText.includes("secret-model"), false);
  assert.equal(bodyText.includes("provider_used"), false);
  assert.equal(bodyText.includes("latency_ms"), false);
  assert.ok(bodyText.includes('"generated_text":"Hola mundo"'));
});

Deno.test("DataPlaneClient.streamVisitorAIAction parses chunk-split SSE, handles error, and falls back to JSON", async () => {
  const originalFetch = globalThis.fetch;
  const encoder = new TextEncoder();
  let mode: "sse" | "error" | "json" = "sse";

  globalThis.fetch = (() => {
    if (mode === "json") {
      return Promise.resolve(
        new Response(
          JSON.stringify({
            site_id: "demo",
            widget_id: "rag-1",
            engine_used: "GENERATIVE_RAG",
            cached: false,
            latency_ms: 0,
            input_tokens: 0,
            output_tokens: 0,
            rag_mode: "markdown_assistant",
            latex_source: null,
            generated_text: "JSON fallback ok",
          }),
          { status: 200, headers: { "Content-Type": "application/json" } },
        ),
      );
    }
    const frames =
      mode === "error"
        ? ['event: error\ndata: {"error":"rate_limited","message":"Too fast","status_code":429}\n\n']
        : [
            'event: status\ndata: {"phase":"retrieving",',
            '"reset":false}\n\nevent: delta\ndata: {"text":"Parte 1 "}\n\n',
            'event: status\ndata: {"phase":"retrying","reset":true}\n\n',
            'event: delta\ndata: {"text":"Final"}\n\n',
            `event: done\ndata: ${JSON.stringify({
              site_id: "demo",
              widget_id: "rag-1",
              engine_used: "GENERATIVE_RAG",
              cached: false,
              latency_ms: 0,
              input_tokens: 0,
              output_tokens: 0,
              rag_mode: "markdown_assistant",
              latex_source: null,
              generated_text: "Final",
            })}\n\n`,
          ];
    const body = new ReadableStream<Uint8Array>({
      start(controller) {
        for (const f of frames) {
          controller.enqueue(encoder.encode(f));
        }
        controller.close();
      },
    });
    return Promise.resolve(
      new Response(body, {
        status: 200,
        headers: { "Content-Type": "text/event-stream; charset=utf-8" },
      }),
    );
  }) as typeof fetch;

  try {
    const client = new DataPlaneClient({
      baseUrl: "https://api.example.test",
      allowFallback: false,
    });
    const statuses: Array<{ phase: string; reset?: boolean }> = [];
    let acc = "";
    const res = await client.streamVisitorAIAction(
      "demo",
      { widget_id: "rag-1", locale: "es", input_text: "Hola" },
      {
        onStatus: (phase, reset) => {
          statuses.push({ phase, reset });
          if (reset) acc = "";
        },
        onDelta: (text) => {
          acc += text;
        },
      },
    );
    assert.deepEqual(statuses, [
      { phase: "retrieving", reset: false },
      { phase: "retrying", reset: true },
    ]);
    assert.equal(acc, "Final");
    assert.equal(res.generated_text, "Final");

    mode = "error";
    let caughtCode = "";
    let caughtStatus = 0;
    try {
      await client.streamVisitorAIAction("demo", {
        widget_id: "rag-1",
        locale: "es",
        input_text: "Hola",
      });
    } catch (err) {
      if (err instanceof DataPlaneHttpError) {
        caughtCode = err.code ?? "";
        caughtStatus = err.status;
      }
    }
    assert.equal(caughtCode, "rate_limited");
    assert.equal(caughtStatus, 429);

    mode = "json";
    const jsonRes = await client.streamVisitorAIAction("demo", {
      widget_id: "rag-1",
      locale: "es",
      input_text: "Hola",
    });
    assert.equal(jsonRes.generated_text, "JSON fallback ok");
  } finally {
    globalThis.fetch = originalFetch;
  }
});

Deno.test("parseMarkdownBlocks preserves ordered list start numbers across interrupted blocks", () => {
  const md = [
    "1. Arquitectura",
    "",
    "Detalle inicial.",
    "",
    "2. Retos",
    "",
    "Detalle técnico.",
    "",
    "3. Métricas",
  ].join("\n");
  const blocks = parseMarkdownBlocks(md);
  const lists = blocks.filter((b) => b.kind === "list");
  assert.equal(lists.length, 3);
  assert.equal(lists[0].kind === "list" ? lists[0].start : undefined, 1);
  assert.equal(lists[1].kind === "list" ? lists[1].start : undefined, 2);
  assert.equal(lists[2].kind === "list" ? lists[2].start : undefined, 3);
});

Deno.test("SiteExperience dispatches awb:fill-rag-prompt and RagSynthesisBox listens to pre-fill prompt", async () => {
  const expSrc = await Deno.readTextFile("src/components/islands/SiteExperience.tsx");
  const ragSrc = await Deno.readTextFile("src/components/islands/RagSynthesisBox.tsx");
  const mdViewSrc = await Deno.readTextFile("src/components/islands/MarkdownBlocksView.tsx");
  const i18nSrc = await Deno.readTextFile("src/lib/i18n.ts");

  assert.ok(expSrc.includes('new CustomEvent("awb:fill-rag-prompt"'));
  assert.ok(ragSrc.includes('window.addEventListener("awb:fill-rag-prompt"'));
  assert.ok(mdViewSrc.includes("start={olStart}"));
  assert.ok(i18nSrc.includes("Generar documento PDF"));
  assert.ok(i18nSrc.includes("Generate PDF document"));
});

Deno.test("resolveSystemStyleId and buildEarlyThemePayload support explicit light/dark system themes and anti-FOUC", async () => {
  const spec: SiteSpec = {
    ...FALLBACK_SITE_SPECS.portfolio,
    design_tokens: {
      ...FALLBACK_SITE_SPECS.portfolio.design_tokens,
      auto_system_theme: true,
      light_style_id: "swiss",
      dark_style_id: "obsidian",
      layout_width: "ultrawide",
      layout_density: "compact",
      desktop_layout: "horizontal_split",
    },
  };
  const styles = getSelectableStyles(spec);
  assert.equal(resolveSystemStyleId(spec, styles, false), "swiss");
  assert.equal(resolveSystemStyleId(spec, styles, true), "obsidian");

  const payload = buildEarlyThemePayload(spec);
  assert.equal(payload.autoSystem, true);
  assert.equal(payload.lightStyleId, "swiss");
  assert.equal(payload.darkStyleId, "obsidian");
  assert.equal(payload.themesById.swiss.colorScheme, "light");
  assert.equal(payload.themesById.obsidian.colorScheme, "dark");

  const layoutSrc = await Deno.readTextFile("src/layouts/SiteLayout.astro");
  assert.ok(layoutSrc.includes('meta name="color-scheme"'));
  assert.ok(layoutSrc.includes("prefers-color-scheme: dark"));

  const expSrc = await Deno.readTextFile("src/components/islands/SiteExperience.tsx");
  assert.ok(expSrc.includes('a[href^="mailto:"]'));
  assert.ok(expSrc.includes("awb-toast-card"));
  assert.ok(expSrc.includes("awb-desktop-split-grid"));
  assert.ok(expSrc.includes('role="tablist"'));
});

Deno.test("compileLatexToPdfFallback cleans article CV color/spacing/hfill macros and fits on 1 page", () => {
  const sampleArticleCv = `\\documentclass[10pt,a4paper]{article}
\\usepackage[margin=1.2cm]{geometry}
\\usepackage{xcolor}
\\definecolor{primary}{HTML}{1B365D}
\\definecolor{accent}{HTML}{2B6CB0}
\\definecolor{muted}{HTML}{555555}
\\begin{document}
\\begin{center}
{\\color{primary}\\Large\\bfseries FRANCISCO LATORRE MENA}\\\\[4pt]
{\\color{accent}\\bfseries Platform \\& Cloud Engineer \\;|\\; AWS \\& GCP \\;|\\; Terraform}\\\\[6pt]
\\faEnvelope\\ flm33p@gmail.com \\quad \\faGlobe\\ flm33p.com \\quad \\faGithub\\ github.com/flm33p
\\end{center}
\\section*{Perfil Profesional}
Ingeniero informático enfocado en soluciones Cloud (AWS/GCP), IaC y seguridad.
\\section*{Proyectos Técnicos}
\\textbf{gcp-agentic-web-builder} \\;(Ver repositorio) \\hfill {\\color{muted}En mantenimiento}
\\section*{Formación Académica}
\\textbf{Grado en Ingeniería Informática} --- Universidad de Jaén \\hfill {\\color{muted}Graduado en 2026}
\\end{document}`;

  const pdfBytes = compileLatexToPdfFallback(sampleArticleCv);
  const pdfText = new TextDecoder("latin1").decode(pdfBytes);

  assert.ok(pdfText.startsWith("%PDF-1.4"));
  assert.ok(pdfText.includes("/Count 1"), "Compact 1-page CV must stay on 1 single page");
  assert.ok(pdfText.includes("FRANCISCO LATORRE MENA"));
  assert.ok(pdfText.includes("En mantenimiento"));
  assert.ok(pdfText.includes("Graduado en 2026"));

  // Must NEVER leak raw color names, spacing brackets, or thin-space semicolons
  assert.equal(pdfText.includes("(primary"), false);
  assert.equal(pdfText.includes("(accent"), false);
  assert.equal(pdfText.includes("(muted"), false);
  assert.equal(pdfText.includes("[4pt]"), false);
  assert.equal(pdfText.includes("[6pt]"), false);
  assert.equal(pdfText.includes(";|;"), false);
  assert.equal(pdfText.includes(";(Ver"), false);
});

Deno.test("formatCatalogLinkLabel and shouldShowCatalogDetailButton adapt links and modal visibility", () => {
  assert.equal(
    formatCatalogLinkLabel("https://github.com/flm33p/gcp-agentic-web-builder", "es"),
    "Ver en GitHub",
  );
  assert.equal(
    formatCatalogLinkLabel("https://github.com/flm33p/gcp-agentic-web-builder", "en"),
    "View on GitHub",
  );
  assert.equal(
    formatCatalogLinkLabel("https://www.coursera.org/account/accomplishments/123", "es"),
    "Ver credencial",
  );
  assert.equal(
    formatCatalogLinkLabel("https://flm33p.com/demo", "es"),
    "flm33p.com",
  );

  const minimalSkillCard = {
    id: "skill-1",
    title: null,
    category: "Sistemas, Virtualización y Redes",
    summary: null,
    description: null,
    url: null,
    tags: ["Proxmox", "Linux", "VLAN"],
    media: [{ assetId: "m1", src: "/api/sites/s/media/m1", mimeType: "image/png", isVideo: false, alt: "" }],
    attributes: [],
  };
  assert.equal(shouldShowCatalogDetailButton(minimalSkillCard, "auto"), false);
  assert.equal(shouldShowCatalogDetailButton(minimalSkillCard, "always"), true);
  assert.equal(shouldShowCatalogDetailButton(minimalSkillCard, "never"), false);

  const richCard = {
    ...minimalSkillCard,
    description: "Arquitectura completa con despliegue serverless en Cloud Run, Terraform y CI/CD automatizado con pruebas e2e y observabilidad.",
  };
  assert.equal(shouldShowCatalogDetailButton(richCard, "auto"), true);
  assert.equal(shouldShowCatalogDetailButton(richCard, "never"), false);
});

Deno.test("compileLatexToPdfFallback emits clickable /Link /URI annotations and preserves line breaks", () => {
  const tex = `\\documentclass[10pt,a4paper]{article}
\\usepackage[margin=1.2cm]{geometry}
\\usepackage{hyperref}
\\begin{document}
\\begin{center}
{\\Large\\bfseries FRANCISCO LATORRE MENA}\\\\[4pt]
Platform \\& Cloud Engineer\\\\[4pt]
flm33p@gmail.com \\quad \\href{https://github.com/flm33p}{github.com/flm33p}
\\end{center}
\\section*{Proyectos Técnicos}
\\textbf{gcp-agentic-web-builder} (\\href{https://github.com/flm33p/gcp-agentic-web-builder}{Ver repositorio}) \\hfill En mantenimiento\\\\
GCP, Terraform, Cloud Run
\\section*{Formación}
\\textbf{Grado en Ingeniería Informática} --- Universidad de Jaén \\hfill Graduado en 2026\\vspace{2pt}TFG: Streaming RTSP/RTP.
\\end{document}`;

  const pdfBytes = compileLatexToPdfFallback(tex);
  const pdfText = new TextDecoder("latin1").decode(pdfBytes);

  assert.ok(pdfText.startsWith("%PDF-1.4"));
  assert.ok(pdfText.includes("/Annots ["), "Page must declare /Annots array for clickable links");
  assert.ok(pdfText.includes("/Subtype /Link"), "PDF must include /Subtype /Link annotations");
  assert.ok(pdfText.includes("/URI (mailto:flm33p@gmail.com)"), "Auto-linked email must emit mailto: URI");
  assert.ok(
    pdfText.includes("/URI (https://github.com/flm33p)"),
    "\\href GitHub profile link must emit clickable URI",
  );
  assert.ok(
    pdfText.includes("/URI (https://github.com/flm33p/gcp-agentic-web-builder)"),
    "\\href repo link must emit clickable URI",
  );
  assert.equal(pdfText.includes("2026TFG:"), false, "\\vspace must separate 2026 and TFG:");
});





