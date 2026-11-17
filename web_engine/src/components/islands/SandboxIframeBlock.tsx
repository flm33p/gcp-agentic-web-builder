import type {
  DesignTokens,
  LocaleCode,
  SandboxIframeConfig,
  SiteSpec,
} from "../../types/openapi.ts";
import { t } from "../../lib/i18n.ts";
import { buildSandboxSrcDoc, sanitizeSandboxAttributes } from "../../lib/sandbox.ts";

export interface SandboxIframeBlockProps {
  title: string;
  config: SandboxIframeConfig;
  tokens: DesignTokens;
  spec: SiteSpec;
  locale: LocaleCode;
}

export function SandboxIframeBlock({
  title,
  config,
  tokens,
  spec,
  locale,
}: SandboxIframeBlockProps) {
  if (!config.enabled) return null;

  const sandboxPolicy = sanitizeSandboxAttributes(
    config.sandbox_attributes,
  ).join(" ");
  const srcDoc = buildSandboxSrcDoc(config, tokens);

  return (
    <div className="refero-surface-card space-y-3 p-5">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 className="text-lg font-semibold">{title}</h3>
        <span className="refero-badge-accent px-2.5 py-0.5 text-xs font-medium">
          {t(spec, locale, "sandbox_notice")}
        </span>
      </div>
      <iframe
        title={title}
        sandbox={sandboxPolicy}
        referrerPolicy="no-referrer"
        srcDoc={srcDoc}
        className="min-h-[190px] w-full border border-refero-border bg-refero-bg"
        style={{ borderRadius: "var(--refero-radius)" }}
      />
    </div>
  );
}
