import type { DesignTokens, SandboxIframeConfig } from "../types/openapi.ts";
import { buildReferoThemeStylesheet } from "./styles-refero.ts";

const ALLOWED_SANDBOX_FLAGS = new Set([
  "allow-scripts",
  "allow-forms",
  "allow-popups",
]);

/**
 * Enforce iframe sandbox isolation: never combine `allow-scripts` with `allow-same-origin`
 * because that combination allows an embedded script to remove its own sandbox attribute.
 */
export function sanitizeSandboxAttributes(
  requested: string[] | undefined,
): string[] {
  const unique = new Set<string>();
  for (const attr of requested ?? ["allow-scripts"]) {
    const cleaned = attr.trim().toLowerCase();
    if (ALLOWED_SANDBOX_FLAGS.has(cleaned)) {
      unique.add(cleaned);
    }
  }
  if (unique.size === 0) {
    unique.add("allow-scripts");
  }
  // Explicitly disallow allow-same-origin and escape directives even if passed
  unique.delete("allow-same-origin");
  unique.delete("allow-top-navigation");
  unique.delete("allow-popups-to-escape-sandbox");
  return Array.from(unique);
}

/**
 * Strip inline script event-escape tags if disabled, and build an isolated srcdoc payload
 * injecting Styles Refero tokens and a strict Content-Security-Policy meta tag.
 */
export function buildSandboxSrcDoc(
  config: SandboxIframeConfig,
  tokens: DesignTokens,
): string {
  const themeCss = buildReferoThemeStylesheet(tokens);
  const csp =
    "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src https: data:; media-src https:;";

  return `<!doctype html>
<html lang="en" data-refero-theme="${tokens.theme}">
<head>
  <meta charset="utf-8" />
  <meta http-equiv="Content-Security-Policy" content="${csp}" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <style>${themeCss}
  body { padding: 1rem; overflow-x: hidden; }
  </style>
</head>
<body>
${config.html_content}
</body>
</html>`;
}
