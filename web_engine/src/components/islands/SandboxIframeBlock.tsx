import type {
  DesignTokens,
  LocaleCode,
  SandboxIframeConfig,
} from "../../types/openapi.ts";
import { buildSandboxSrcDoc, sanitizeSandboxAttributes } from "../../lib/sandbox.ts";

export interface SandboxIframeBlockProps {
  title: string;
  config: SandboxIframeConfig;
  tokens: DesignTokens;
  locale?: LocaleCode;
}

export function SandboxIframeBlock({
  title,
  config,
  tokens,
}: SandboxIframeBlockProps) {
  if (!config.enabled) return null;

  const sandboxPolicy = sanitizeSandboxAttributes(
    config.sandbox_attributes,
  ).join(" ");
  const srcDoc = buildSandboxSrcDoc(config, tokens);

  return (
    <div className="refero-surface-card space-y-3 p-5">
      {title && <h3 className="text-lg font-semibold">{title}</h3>}
      <iframe
        title={title || "Interactive block"}
        sandbox={sandboxPolicy}
        referrerPolicy="no-referrer"
        srcDoc={srcDoc}
        className="min-h-[190px] w-full border border-refero-border bg-refero-bg"
        style={{ borderRadius: "var(--refero-radius)" }}
      />
    </div>
  );
}
