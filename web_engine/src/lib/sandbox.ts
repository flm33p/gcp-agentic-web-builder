import type {
  DesignTokens,
  LocaleCode,
  SandboxIframeConfig,
} from "../types/openapi.ts";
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

export interface BuildSandboxSrcDocOptions {
  locale?: LocaleCode;
  frameId?: string;
}

/**
 * Build an isolated HTML5 srcdoc document with design tokens and a strict Content-Security-Policy meta tag.
 */
export function buildSandboxSrcDoc(
  config: SandboxIframeConfig,
  tokens: DesignTokens,
  options?: BuildSandboxSrcDocOptions,
): string {
  const themeCss = buildDesignTokensStylesheet(tokens);
  const rawHtml = (config.html_content || "").replace(/<base\b[^>]*>/gi, "");
  const safeLocale: LocaleCode =
    options?.locale === "es" || options?.locale === "en"
      ? options.locale
      : "en";
  const allowScripts = sanitizeSandboxAttributes(
    config.sandbox_attributes,
  ).includes("allow-scripts");
  const frameId = options?.frameId?.trim();

  const heightScript =
    allowScripts && frameId
      ? `<script>(function(){var fid=${JSON.stringify(frameId)};var last=0;function send(){try{var b=document.body;var d=document.documentElement;var h=Math.max(b?b.scrollHeight:0,d?d.scrollHeight:0);if(h>0&&Math.abs(h-last)>2){last=h;window.parent.postMessage({type:"awb:sandbox-height",frameId:fid,height:h},"*");}}catch(e){}}if(document.readyState==="loading"){document.addEventListener("DOMContentLoaded",send,{once:true});}else{send();}window.addEventListener("load",send);if(typeof ResizeObserver!=="undefined"&&document.body){new ResizeObserver(send).observe(document.body);}if(typeof MutationObserver!=="undefined"&&document.body){new MutationObserver(send).observe(document.body,{childList:true,subtree:true,attributes:true});}setTimeout(send,60);setTimeout(send,250);})();<` +
        `/script>`
      : "";

  return `<!doctype html>
<html lang="${safeLocale}" data-awb-theme="${tokens.theme}">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data: https:; font-src https: data:;" />
  <style>${themeCss}
body {
  padding: 1rem;
  box-sizing: border-box;
}</style>
</head>
<body>
${rawHtml}
${heightScript}
</body>
</html>`;
}
