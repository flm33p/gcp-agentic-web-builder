import { useState } from "react";
import type {
  InferenceBinding,
  LocaleCode,
  SemaphoreLevel,
  SiteSpec,
  VisitorAIActionResponse,
} from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import { semaphoreLabel, t } from "../../lib/i18n.ts";

export interface SemaphoreEvaluatorProps {
  siteId: string;
  widgetId: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  binding?: InferenceBinding;
  sampleInput?: string;
  apiBaseUrl: string;
}

const SEMAPHORE_STYLES: Record<
  SemaphoreLevel,
  { dot: string; badgeClass: string; barClass: string }
> = {
  strong: {
    dot: "🟢",
    badgeClass: "bg-emerald-500/20 text-emerald-400 border-emerald-500/40",
    barClass: "bg-emerald-500",
  },
  medium: {
    dot: "🟠",
    badgeClass: "bg-amber-500/20 text-amber-400 border-amber-500/40",
    barClass: "bg-amber-500",
  },
  weak: {
    dot: "🔴",
    badgeClass: "bg-rose-500/20 text-rose-400 border-rose-500/40",
    barClass: "bg-rose-500",
  },
};

export function SemaphoreEvaluator({
  siteId,
  widgetId,
  title,
  locale,
  spec,
  binding,
  sampleInput,
  apiBaseUrl,
}: SemaphoreEvaluatorProps) {
  const [inputText, setInputText] = useState<string>(
    sampleInput ??
      "Workstation Laptop: NVIDIA RTX 4070 8GB, 32GB DDR5 RAM, 1TB NVMe SSD, OLED",
  );
  const [result, setResult] = useState<VisitorAIActionResponse | null>(null);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState<boolean>(false);

  const handleEvaluate = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!inputText.trim()) return;
    setSubmitting(true);
    setErrorMsg(null);
    try {
      const client = new DataPlaneClient({ baseUrl: apiBaseUrl, allowFallback: true });
      const res = await client.runVisitorAIAction(siteId, {
        widget_id: widgetId,
        locale,
        input_text: inputText,
        decision_questions:
          binding?.decision_questions && binding.decision_questions.length > 0
            ? binding.decision_questions
            : undefined,
      });
      setResult(res);
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : "Evaluation failed");
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="refero-surface-card space-y-4 p-6">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 className="text-lg font-semibold">{title}</h3>
        <span className="refero-badge-accent px-2.5 py-0.5 text-xs font-medium">
          {t(spec, locale, "decision_badge")} · {binding?.model_name ?? "gemini-decision-1"}
        </span>
      </div>

      <form onSubmit={(e) => void handleEvaluate(e)} className="space-y-3">
        <textarea
          rows={3}
          value={inputText}
          onChange={(e) => setInputText(e.target.value)}
          placeholder={t(spec, locale, "decision_placeholder")}
          aria-label={title}
          className="w-full border border-refero-border bg-refero-bg p-3 text-sm text-refero-text placeholder:text-refero-muted focus:outline-none focus:ring-2 focus:ring-refero-primary"
          style={{ borderRadius: "var(--refero-radius)" }}
        />
        <div className="flex flex-wrap items-center justify-between gap-3">
          <button
            type="submit"
            disabled={submitting}
            className="refero-btn-primary px-4 py-2 text-sm font-semibold disabled:opacity-60"
          >
            {submitting
              ? t(spec, locale, "evaluating")
              : t(spec, locale, "decision_evaluate_cta")}
          </button>

          {result && (
            <div className="flex items-center gap-3 text-xs text-refero-muted">
              <span>
                {result.provider_used} ({result.model_used})
              </span>
              <span>
                {t(spec, locale, "latency_label")}: {result.latency_ms.toFixed(1)} ms
              </span>
              <span className="font-mono text-refero-accent">
                output_tokens={result.output_tokens}
              </span>
            </div>
          )}
        </div>
      </form>

      {errorMsg && (
        <p role="alert" className="text-sm text-rose-400">
          {errorMsg}
        </p>
      )}

      {result?.decision_answers && (
        <div className="grid gap-4 md:grid-cols-2" aria-live="polite">
          {Object.values(result.decision_answers).map((ans) => {
            const style = SEMAPHORE_STYLES[ans.semaphore];
            return (
              <div
                key={ans.question_id}
                className="border border-refero-border bg-refero-bg/60 p-4"
                style={{ borderRadius: "var(--refero-radius)" }}
              >
                <div className="mb-3 flex items-center justify-between gap-2">
                  <span className="text-sm font-semibold">{ans.question_id}</span>
                  <span
                    className={`border px-2.5 py-0.5 text-xs font-bold ${style.badgeClass}`}
                    style={{ borderRadius: "var(--refero-radius)" }}
                  >
                    {style.dot} {semaphoreLabel(ans.semaphore, locale)} (
                    {Math.round(ans.confidence * 100)}%)
                  </span>
                </div>

                <div className="space-y-2">
                  {ans.probabilities.map((opt) => {
                    const pct = Math.round(opt.probability * 100);
                    return (
                      <div key={opt.option_id} className="space-y-1">
                        <div className="flex justify-between text-xs">
                          <span>{opt.label ?? opt.option_id}</span>
                          <span className="font-mono">{pct}%</span>
                        </div>
                        <div className="h-2 w-full overflow-hidden bg-slate-800/40">
                          <div
                            className={`h-full ${style.barClass}`}
                            style={{ width: `${pct}%` }}
                          />
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
