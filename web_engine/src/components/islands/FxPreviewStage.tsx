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
      Object.prototype.hasOwnProperty.call(DESIGN_THEME_PRESETS, themeId)
        ? themeId
        : "bento"
    ) as StyleTheme;
    return resolveDesignTokens(undefined, safeTheme);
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
