import { useEffect, useId, useMemo, useRef, useState } from "react";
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
  const frameId = useId();
  const iframeRef = useRef<HTMLIFrameElement | null>(null);
  const minHeightPx = Math.max(160, Math.min(900, config.height_px ?? 320));
  const [measuredHeight, setMeasuredHeight] = useState<number>(minHeightPx);

  const sandboxPolicy = sanitizeSandboxAttributes(
    config.sandbox_attributes,
  ).join(" ");
  const srcDoc = useMemo(
    () => buildSandboxSrcDoc(config, tokens, { locale, frameId }),
    [config, tokens, locale, frameId],
  );

  useEffect(() => {
    setMeasuredHeight(minHeightPx);
  }, [minHeightPx, srcDoc]);

  useEffect(() => {
    if (typeof window === "undefined") return;
    const onMessage = (event: MessageEvent) => {
      if (event.source !== iframeRef.current?.contentWindow) return;
      const data = event.data as
        | { type?: unknown; frameId?: unknown; height?: unknown }
        | null
        | undefined;
      if (
        !data ||
        data.type !== "awb:sandbox-height" ||
        data.frameId !== frameId ||
        typeof data.height !== "number" ||
        !Number.isFinite(data.height)
      ) {
        return;
      }
      const clamped = Math.max(minHeightPx, Math.min(1200, Math.ceil(data.height)));
      setMeasuredHeight(clamped);
    };
    window.addEventListener("message", onMessage);
    return () => window.removeEventListener("message", onMessage);
  }, [frameId, minHeightPx]);

  if (!config.enabled) return null;

  const localizedTitle =
    (locale === "es" ? config.title_es : config.title_en) ||
    config.title_es ||
    config.title_en ||
    "";
  const effectiveHeight = Math.max(minHeightPx, Math.min(1200, measuredHeight));

  if (config.frameless) {
    return (
      <div className="awb-showcase-stage space-y-4">
        {localizedTitle && (
          <h3 className="font-heading text-xl font-bold tracking-tight text-awb-text">
            {localizedTitle}
          </h3>
        )}
        <iframe
          ref={iframeRef}
          title={localizedTitle || title}
          sandbox={sandboxPolicy}
          referrerPolicy="no-referrer"
          srcDoc={srcDoc}
          className="w-full border border-awb-border bg-awb-bg"
          style={{
            height: `${effectiveHeight}px`,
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
        ref={iframeRef}
        title={localizedTitle || title}
        sandbox={sandboxPolicy}
        referrerPolicy="no-referrer"
        srcDoc={srcDoc}
        className="w-full border border-awb-border bg-awb-bg"
        style={{
          height: `${effectiveHeight}px`,
          borderRadius: "var(--awb-radius)",
        }}
      />
    </div>
  );
}
