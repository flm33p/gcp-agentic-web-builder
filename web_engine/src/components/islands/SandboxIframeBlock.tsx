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
  const localizedTitle =
    (locale === "es" ? config.title_es : config.title_en) ||
    config.title_es ||
    config.title_en ||
    "";
  const heightPx = Math.max(160, Math.min(900, config.height_px ?? 320));

  if (config.frameless) {
    return (
      <div className="awb-showcase-stage space-y-4">
        {localizedTitle && (
          <h3 className="font-heading text-xl font-bold tracking-tight text-awb-text">
            {localizedTitle}
          </h3>
        )}
        <iframe
          title={localizedTitle || title}
          sandbox={sandboxPolicy}
          referrerPolicy="no-referrer"
          srcDoc={srcDoc}
          className="w-full border border-awb-border bg-awb-bg"
          style={{
            height: `${heightPx}px`,
            borderRadius: "var(--awb-radius)",
          }}
        />
      </div>
    );
  }

  return (
    <div className="awb-surface-card space-y-3 p-5">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 className="text-lg font-semibold">{localizedTitle || title}</h3>
        <span className="awb-badge-accent px-2.5 py-0.5 text-xs font-medium">
          {t(spec, locale, "sandbox_notice")}
        </span>
      </div>
      <iframe
        title={localizedTitle || title}
        sandbox={sandboxPolicy}
        referrerPolicy="no-referrer"
        srcDoc={srcDoc}
        className="w-full border border-awb-border bg-awb-bg"
        style={{
          height: `${heightPx}px`,
          borderRadius: "var(--awb-radius)",
        }}
      />
    </div>
  );
}
