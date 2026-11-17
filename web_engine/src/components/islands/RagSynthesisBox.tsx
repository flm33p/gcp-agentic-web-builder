import { useState } from "react";
import type {
  InferenceBinding,
  LocaleCode,
  SiteSpec,
  VisitorAIActionResponse,
} from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import { t } from "../../lib/i18n.ts";

export interface RagSynthesisBoxProps {
  siteId: string;
  widgetId: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  binding?: InferenceBinding;
  apiBaseUrl: string;
}

export function RagSynthesisBox({
  siteId,
  widgetId,
  title,
  locale,
  spec,
  binding,
  apiBaseUrl,
}: RagSynthesisBoxProps) {
  const [prompt, setPrompt] = useState<string>("");
  const [useByok, setUseByok] = useState<boolean>(false);
  const [byokKey, setByokKey] = useState<string>("");
  const [result, setResult] = useState<VisitorAIActionResponse | null>(null);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState<boolean>(false);

  const allowByok = binding?.allow_visitor_byok ?? false;

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!prompt.trim()) return;
    setSubmitting(true);
    setErrorMsg(null);
    try {
      const client = new DataPlaneClient({ baseUrl: apiBaseUrl, allowFallback: true });
      const res = await client.runVisitorAIAction(siteId, {
        widget_id: widgetId,
        locale,
        input_text: prompt,
        byok_api_key: useByok && byokKey.trim() ? byokKey.trim() : null,
      });
      setResult(res);
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : "RAG request failed");
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="refero-surface-card space-y-4 p-6">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 className="text-lg font-semibold">{title}</h3>
        <span className="refero-badge-accent px-2.5 py-0.5 text-xs font-medium">
          {t(spec, locale, "rag_badge")} · {binding?.model_name ?? "gemini-4-hydrogen"}
        </span>
      </div>

      <form onSubmit={(e) => void handleSubmit(e)} className="space-y-3">
        <textarea
          rows={4}
          value={prompt}
          onChange={(e) => setPrompt(e.target.value)}
          placeholder={t(spec, locale, "rag_placeholder")}
          aria-label={title}
          className="w-full border border-refero-border bg-refero-bg p-3 text-sm text-refero-text placeholder:text-refero-muted focus:outline-none focus:ring-2 focus:ring-refero-primary"
          style={{ borderRadius: "var(--refero-radius)" }}
        />

        {allowByok && (
          <div className="space-y-2">
            <label className="flex items-center gap-2 text-xs text-refero-muted">
              <input
                type="checkbox"
                checked={useByok}
                onChange={(e) => setUseByok(e.target.checked)}
              />
              {t(spec, locale, "byok_toggle")}
            </label>
            {useByok && (
              <input
                type="password"
                value={byokKey}
                onChange={(e) => setByokKey(e.target.value)}
                placeholder={t(spec, locale, "byok_placeholder")}
                autoComplete="off"
                className="w-full border border-refero-border bg-refero-bg px-3 py-1.5 text-xs text-refero-text"
                style={{ borderRadius: "var(--refero-radius)" }}
              />
            )}
          </div>
        )}

        <div className="flex flex-wrap items-center justify-between gap-3">
          <button
            type="submit"
            disabled={submitting}
            className="refero-btn-primary px-4 py-2 text-sm font-semibold disabled:opacity-60"
          >
            {submitting
              ? t(spec, locale, "generating")
              : t(spec, locale, "rag_submit_cta")}
          </button>

          {result?.generated_text && (
            <button
              type="button"
              onClick={() => window.print()}
              className="border border-refero-border px-3 py-1.5 text-xs font-medium text-refero-text hover:opacity-80"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              {t(spec, locale, "print_pdf_cta")}
            </button>
          )}
        </div>
      </form>

      {errorMsg && (
        <p role="alert" className="text-sm text-rose-400">
          {errorMsg}
        </p>
      )}

      {result?.generated_text && (
        <div
          aria-live="polite"
          className="space-y-2 border border-refero-border bg-refero-bg/70 p-4"
          style={{ borderRadius: "var(--refero-radius)" }}
        >
          <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-refero-muted">
            <span>
              {result.provider_used} ({result.model_used})
            </span>
            <span>
              {result.latency_ms.toFixed(1)} ms · tokens={result.input_tokens}+
              {result.output_tokens}
            </span>
          </div>
          <pre className="whitespace-pre-wrap font-body text-sm leading-relaxed text-refero-text">
            {result.generated_text}
          </pre>
        </div>
      )}
    </div>
  );
}
