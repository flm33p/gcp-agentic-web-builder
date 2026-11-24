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
      const client = new DataPlaneClient({ baseUrl: apiBaseUrl });
      const res = await client.runVisitorAIAction(siteId, {
        widget_id: widgetId,
        locale,
        input_text: inputText.trim(),
        decision_questions: binding?.decision_questions ?? null,
      });
      setResult(res);
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : String(err));
    } finally {
      setSubmitting(false);
    }
  };

  const globalScore = result?.global_score ?? null;
  const globalStyle = globalScore
    ? SEMAPHORE_STYLES[globalScore.semaphore]
    : null;

  return (
    <div className="awb-surface-card space-y-4 p-6">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 className="text-lg font-bold">{title}</h3>
        <span className="awb-badge-accent px-2.5 py-0.5 text-xs font-medium">
          {t(spec, locale, "decision_badge")} · System 1
        </span>
      </div>

      <form onSubmit={(e) => void handleEvaluate(e)} className="space-y-3">
        <textarea
          rows={3}
          value={inputText}
          onChange={(e) => setInputText(e.target.value)}
          placeholder={t(spec, locale, "decision_placeholder")}
          className="w-full border border-awb-border bg-awb-bg p-3 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
          style={{ borderRadius: "var(--awb-radius)" }}
        />

        <div className="flex flex-wrap items-center justify-between gap-3">
          <button
            type="submit"
            disabled={submitting}
            className="awb-btn-primary px-4 py-2 text-sm font-semibold disabled:opacity-60"
          >
            {submitting
              ? locale === "es"
                ? "Evaluando..."
                : "Scoring..."
              : t(spec, locale, "decision_cta")}
          </button>

          {result && (
            <div className="flex items-center gap-3 text-xs text-awb-muted">
              <span>
                {result.provider_used} ({result.model_used})
              </span>
              <span>
                {t(spec, locale, "latency_label")}:{" "}
                {result.latency_ms.toFixed(1)} ms
              </span>
              <span className="font-mono text-awb-accent">
                output_tokens={result.output_tokens}
              </span>
            </div>
          )}
        </div>
      </form>

      {errorMsg && (
        <p className="rounded border border-rose-500/40 bg-rose-500/10 p-3 text-xs text-rose-400">
          {errorMsg}
        </p>
      )}

      {globalScore && globalStyle && (
        <div
          className="border border-awb-border bg-awb-bg p-4"
          style={{ borderRadius: "var(--awb-radius)" }}
        >
          <div className="mb-2 flex flex-wrap items-center justify-between gap-2">
            <div>
              <p className="text-xs uppercase tracking-wider text-awb-muted">
                {locale === "es" ? "Score Global Ponderado" : "Weighted Global Score"}
              </p>
              <p className="text-2xl font-bold text-awb-primary">
                {globalScore.percentage}%
              </p>
            </div>
            <span
              className={`inline-flex items-center gap-1.5 rounded-full border px-3 py-1 text-xs font-semibold ${globalStyle.badgeClass}`}
            >
              <span>{globalStyle.dot}</span>
              <span>{semaphoreLabel(globalScore.semaphore, locale)}</span>
              <span className="font-mono opacity-80">
                ({globalScore.criteria_count})
              </span>
            </span>
          </div>
          <div className="h-2.5 w-full overflow-hidden rounded-full bg-black/20">
            <div
              className={`h-full transition-all duration-300 ${globalStyle.barClass}`}
              style={{
                width: `${Math.max(4, Math.min(100, globalScore.percentage))}%`,
              }}
            />
          </div>
        </div>
      )}

      {result?.decision_answers && (
        <div className="grid gap-3 md:grid-cols-2">
          {Object.values(result.decision_answers).map((ans) => {
            const style = SEMAPHORE_STYLES[ans.semaphore];
            const pct = Math.round(ans.normalized_score * 100);
            const questionDef = binding?.decision_questions.find(
              (q) => q.question_id === ans.question_id,
            );
            return (
              <div
                key={ans.question_id}
                className="border border-awb-border bg-awb-bg/60 p-4"
                style={{ borderRadius: "var(--awb-radius)" }}
              >
                <div className="mb-2 flex items-center justify-between gap-2">
                  <span className="text-xs font-semibold">
                    {questionDef?.label ?? ans.question_id}
                  </span>
                  <div className="flex items-center gap-2">
                    {questionDef && (
                      <span className="text-[11px] text-awb-muted">
                        w={questionDef.weight.toFixed(1)}
                      </span>
                    )}
                    <span
                      className={`inline-flex items-center gap-1 rounded-full border px-2 py-0.5 text-[11px] font-semibold ${style.badgeClass}`}
                    >
                      <span>{style.dot}</span>
                      <span>{semaphoreLabel(ans.semaphore, locale)}</span>
                    </span>
                  </div>
                </div>

                <div
                  className="mb-2 h-2 w-full overflow-hidden bg-black/20"
                  style={{ borderRadius: "var(--awb-radius)" }}
                >
                  <div
                    className={`h-full transition-all duration-300 ${style.barClass}`}
                    style={{ width: `${Math.max(5, Math.min(100, pct))}%` }}
                  />
                </div>

                <div className="flex flex-wrap items-center justify-between text-xs text-awb-muted">
                  <span>
                    {ans.winning_option ??
                      (ans.noul_probability !== null
                        ? `${Math.round(ans.noul_probability * 100)}% YES`
                        : `${pct}%`)}
                  </span>
                  <span className="font-mono">
                    conf={Math.round(ans.confidence * 100)}%
                  </span>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
