import { type CSSProperties, useMemo, useState } from "react";
import {
  DESIGN_THEME_PRESETS,
  designTokensToCssVars,
  resolveDesignTokens,
} from "../../lib/design-tokens.ts";
import type { StyleTheme } from "../../types/openapi.ts";
import { resolvePreviewEffect } from "../reactbits/registry.tsx";

export interface FxPreviewStageProps {
  effectId: string;
  themeId: string;
}

export function FxPreviewStage({ effectId, themeId }: FxPreviewStageProps) {
  const [replayKey, setReplayKey] = useState(0);
  const entry = useMemo(() => resolvePreviewEffect(effectId), [effectId]);
  const tokens = useMemo(() => {
    const safeTheme = (
      themeId in DESIGN_THEME_PRESETS ? themeId : "bento"
    ) as StyleTheme;
    const preset = DESIGN_THEME_PRESETS[safeTheme];
    return resolveDesignTokens(
      {
        theme: preset.theme,
        style_id: preset.style_id,
        style_name: preset.label,
        primary_color: preset.primary_color,
        accent_color: preset.accent_color,
        background_color: preset.background_color,
        surface_color: preset.surface_color,
        text_color: preset.text_color,
        muted_color: preset.muted_color,
        border_color: preset.border_color,
        active_bg_color: preset.active_bg_color,
        active_text_color: preset.active_text_color,
        font_heading: preset.font_heading,
        font_body: preset.font_body,
        border_radius_px: preset.border_radius_px,
        color_scheme: preset.color_scheme,
      },
      safeTheme,
    );
  }, [themeId]);
  const cssVars = useMemo(() => designTokensToCssVars(tokens), [tokens]);

  return (
    <div
      data-awb-theme={tokens.theme}
      style={cssVars as CSSProperties}
      className="flex min-h-screen w-full flex-col justify-between bg-awb-bg p-4 text-awb-text"
    >
      <div className="flex items-center justify-between gap-2 text-[11px] text-awb-muted">
        <span className="font-semibold text-awb-text">
          {entry.descriptor.name} ·{" "}
          <code className="rounded bg-awb-surface px-1.5 py-0.5 text-[10px] border border-awb-border">
            {entry.descriptor.attrName}="{entry.descriptor.id}"
          </code>
        </span>
        {entry.descriptor.replayable && (
          <button
            type="button"
            onClick={() => setReplayKey((k) => k + 1)}
            className="rounded-md border border-awb-border bg-awb-surface px-2 py-0.5 text-[11px] font-semibold text-awb-text transition hover:opacity-85"
          >
            ↻ Replay
          </button>
        )}
      </div>

      <div className="my-auto flex items-center justify-center py-4">
        {entry.renderPreview(replayKey)}
      </div>

      <div className="text-center text-[11px] text-awb-muted">
        {entry.descriptor.hintEs}
      </div>
    </div>
  );
}
