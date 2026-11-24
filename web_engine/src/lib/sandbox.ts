import type { DesignTokens, SandboxIframeConfig } from "../types/openapi.ts";
import { buildDesignTokensStylesheet } from "./design-tokens.ts";

const ALLOWED_SANDBOX_FLAGS = new Set(["allow-scripts", "allow-forms"]);

/**
 * Strip privileged iframe flags (strictly forbid allow-same-origin) to enforce Origin isolation.
 */
export function sanitizeSandboxAttributes(
  requested: string[] | undefined,
): string[] {
  const safe: string[] = [];
  for (const attr of requested ?? ["allow-scripts"]) {
    if (ALLOWED_SANDBOX_FLAGS.has(attr) && !safe.includes(attr)) {
      safe.push(attr);
    }
  }
  return safe.length > 0 ? safe : ["allow-scripts"];
}

/**
 * Build an isolated HTML5 srcdoc document with design tokens and a strict Content-Security-Policy meta tag.
 */
export function buildSandboxSrcDoc(
  config: SandboxIframeConfig,
  tokens: DesignTokens,
): string {
  const themeCss = buildDesignTokensStylesheet(tokens);
  const rawHtml = (config.html_content || "").replace(/<base\b[^>]*>/gi, "");

  return `<!doctype html>
<html lang="en" data-awb-theme="${tokens.theme}">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data: https:; font-src https: data:;" />
  <style>${themeCss}</style>
</head>
<body style="padding:1rem;background:transparent;">
${rawHtml}
</body>
</html>`;
}
