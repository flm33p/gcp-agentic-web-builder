import { type FormEvent, useEffect, useMemo, useState } from "react";
import type {
  ComponentSpec,
  DecisionAnswerResult,
  DecisionCriterionRole,
  DecisionQuestionSpec,
  EvaluatorInputField,
  GlobalDecisionScore,
  InferenceBinding,
  LocaleCode,
  RetrievedWebSource,
  SemaphoreLevel,
  SiteSpec,
  VisitorAIActionResponse,
} from "../../types/openapi.ts";
import { DataPlaneClient, formatAIActionError } from "../../lib/api-client.ts";
import {
  buildEvaluationPayloadText,
  buildInitialFieldValues,
  computeAverageNormalizedScore,
  formatCriterionLabel,
  formatOptionLabel,
  getSelectOptionLabel,
  getSelectOptions,
  resolveComparisonWinner,
  resolveVerdictOption,
} from "../../lib/evaluator-helpers.ts";
import { semaphoreLabel, t } from "../../lib/i18n.ts";

export interface SemaphoreEvaluatorProps {
  siteId: string;
  widgetId: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  component?: ComponentSpec;
  binding?: InferenceBinding;
  sampleInput?: string;
  prefillInput?: string;
  onOpenLegal?: () => void;
}

const SEMAPHORE_STYLES: Record<
  SemaphoreLevel,
  { dot: string; badgeClass: string; barClass: string; strokeColor: string }
> = {
  strong: {
    dot: "●",
    badgeClass: "bg-emerald-500/15 text-emerald-500 border-emerald-500/40",
    barClass: "bg-emerald-500",
    strokeColor: "#10b981",
  },
  medium: {
    dot: "●",
    badgeClass: "bg-amber-500/15 text-amber-500 border-amber-500/40",
    barClass: "bg-amber-500",
    strokeColor: "#f59e0b",
  },
  weak: {
    dot: "●",
    badgeClass: "bg-rose-500/15 text-rose-500 border-rose-500/40",
    barClass: "bg-rose-500",
    strokeColor: "#f43f5e",
  },
};

function RadialScoreGauge({
  percentage,
  semaphore,
}: {
  percentage: number;
  semaphore: SemaphoreLevel;
}) {
  const clamped = Math.max(0, Math.min(100, Math.round(percentage)));
  const radius = 32;
  const circumference = 2 * Math.PI * radius;
  const offset = circumference - (clamped / 100) * circumference;
  const stroke = SEMAPHORE_STYLES[semaphore].strokeColor;

  return (
    <div className="relative flex h-20 w-20 shrink-0 items-center justify-center">
      <svg className="h-20 w-20 -rotate-90" viewBox="0 0 80 80" aria-hidden="true">
        <circle
          cx="40"
          cy="40"
          r={radius}
          fill="none"
          stroke="currentColor"
          strokeWidth="6"
          className="text-awb-border"
        />
        <circle
          cx="40"
          cy="40"
          r={radius}
          fill="none"
          stroke={stroke}
          strokeWidth="6"
          strokeLinecap="round"
          strokeDasharray={circumference}
          strokeDashoffset={offset}
          style={{ transition: "stroke-dashoffset 0.5s ease" }}
        />
      </svg>
      <span className="absolute text-base font-extrabold text-awb-text">
        {clamped}%
      </span>
    </div>
  );
}

export function SemaphoreEvaluator({
  siteId,
  widgetId,
  title,
  locale,
  spec,
  component,
  binding,
  sampleInput,
  prefillInput,
  onOpenLegal,
}: SemaphoreEvaluatorProps) {
  const schema =
    component?.evaluator_input_schema ?? binding?.evaluator_input_schema ?? null;
  const schemaFields = useMemo(() => schema?.fields ?? [], [schema]);
  const supportsComparison = Boolean(schema?.supports_comparison);
  const webCfg = binding?.web_context_config;
  const hasUrlFetch = Boolean(webCfg?.enable_url_fetch);
  const hasWebSearch = Boolean(webCfg?.enable_web_search);
  const webEnrichmentEnabled = hasUrlFetch || hasWebSearch;

  const [compareMode, setCompareMode] = useState<boolean>(false);
  const [valuesA, setValuesA] = useState<Record<string, string | number | boolean>>(
    () => buildInitialFieldValues(schemaFields),
  );
  const [valuesB, setValuesB] = useState<Record<string, string | number | boolean>>(
    () => buildInitialFieldValues(schemaFields),
  );
  const [freeTextA, setFreeTextA] = useState<string>("");
  const [freeTextB, setFreeTextB] = useState<string>("");
  const [result, setResult] = useState<VisitorAIActionResponse | null>(null);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState<boolean>(false);

  useEffect(() => {
    if (!prefillInput || !prefillInput.trim()) return;
    if (schemaFields.length > 0) {
      const targetField =
        schemaFields.find(
          (f) => f.field_type === "textarea" || f.field_type === "text",
        ) ?? schemaFields[0];
      if (
        targetField &&
        (targetField.field_type === "textarea" ||
          targetField.field_type === "text")
      ) {
        setValuesA((prev) => ({ ...prev, [targetField.field_id]: prefillInput }));
        return;
      }
    }
    setFreeTextA(prefillInput);
  }, [prefillInput, schemaFields]);

  const questionById = useMemo(() => {
    const map = new Map<string, DecisionQuestionSpec>();
    for (const q of binding?.decision_questions ?? []) {
      map.set(q.question_id, q);
    }
    return map;
  }, [binding?.decision_questions]);

  const exampleText =
    (locale === "es"
      ? schema?.example_input_es?.trim()
      : schema?.example_input_en?.trim()) ||
    schema?.example_input_es?.trim() ||
    schema?.example_input_en?.trim() ||
    sampleInput?.trim() ||
    "";

  const exampleComparisonText =
    (locale === "es"
      ? schema?.example_comparison_es?.trim()
      : schema?.example_comparison_en?.trim()) ||
    schema?.example_comparison_es?.trim() ||
    schema?.example_comparison_en?.trim() ||
    "";

  const labelA =
    (locale === "es"
      ? schema?.comparison_label_a_es
      : schema?.comparison_label_a_en) ||
    (locale === "es" ? "Opción A" : "Option A");
  const labelB =
    (locale === "es"
      ? schema?.comparison_label_b_es
      : schema?.comparison_label_b_en) ||
    (locale === "es" ? "Opción B" : "Option B");
  const submitLabel =
    (locale === "es" ? schema?.submit_label_es : schema?.submit_label_en) ||
    t(spec, locale, "decision_evaluate_cta");

  const applyExample = () => {
    if (!exampleText) return;
    const exampleB =
      exampleComparisonText ||
      (locale === "es"
        ? `Alternativa B (baseline comparativa): ${exampleText}`
        : `Option B (comparison baseline): ${exampleText}`);
    if (schemaFields.length > 0) {
      const targetField =
        schemaFields.find(
          (f) => f.field_type === "textarea" || f.field_type === "text",
        ) ?? schemaFields[0];
      if (
        targetField &&
        (targetField.field_type === "textarea" ||
          targetField.field_type === "text")
      ) {
        setValuesA((prev) => ({ ...prev, [targetField.field_id]: exampleText }));
        if (compareMode) {
          setValuesB((prev) => ({ ...prev, [targetField.field_id]: exampleB }));
        }
        return;
      }
    }
    setFreeTextA(exampleText);
    if (compareMode) {
      setFreeTextB(exampleB);
    }
  };

  const handleEvaluate = async (e: FormEvent) => {
    e.preventDefault();
    const payloadA = buildEvaluationPayloadText(
      schemaFields,
      valuesA,
      freeTextA,
      locale,
    );
    if (!payloadA.inputText) {
      setErrorMsg(
        locale === "es"
          ? "Completa al menos un campo antes de evaluar."
          : "Complete at least one field before evaluating.",
      );
      return;
    }

    let payloadB: {
      inputText: string;
      structuredInputs: Record<string, unknown>;
    } | null = null;
    if (compareMode) {
      payloadB = buildEvaluationPayloadText(
        schemaFields,
        valuesB,
        freeTextB,
        locale,
      );
      if (!payloadB.inputText) {
        setErrorMsg(
          locale === "es"
            ? `Completa los datos de ${labelB} para comparar.`
            : `Complete ${labelB} inputs to run comparison.`,
        );
        return;
      }
    }

    setSubmitting(true);
    setErrorMsg(null);
    setResult(null);
    try {
      const client = new DataPlaneClient({ baseUrl: "", allowFallback: false });
      const res = await client.runVisitorAIAction(siteId, {
        widget_id: widgetId,
        locale,
        input_text: payloadA.inputText,
        structured_inputs: payloadA.structuredInputs,
        comparison_input_text: payloadB ? payloadB.inputText : null,
        comparison_structured_inputs: payloadB ? payloadB.structuredInputs : {},
      });
      setResult(res);
    } catch (err) {
      setErrorMsg(formatAIActionError(err, spec, locale));
    } finally {
      setSubmitting(false);
    }
  };

  const renderFieldInput = (
    field: EvaluatorInputField,
    sidePrefix: "a" | "b",
    values: Record<string, string | number | boolean>,
    setValues: (
      updater: (
        prev: Record<string, string | number | boolean>,
      ) => Record<string, string | number | boolean>,
    ) => void,
  ) => {
    const fieldLabel =
      (locale === "es" ? field.label_es : field.label_en) ||
      field.label_es ||
      field.label_en ||
      field.field_id;
    const placeholder =
      (locale === "es" ? field.placeholder_es : field.placeholder_en) || "";
    const inputId = `${widgetId}-${sidePrefix}-${field.field_id}`;
    const value = values[field.field_id] ?? "";

    if (field.field_type === "boolean") {
      return (
        <label
          key={field.field_id}
          htmlFor={inputId}
          className="flex cursor-pointer items-center gap-2 border border-awb-border bg-awb-bg px-3 py-2 text-sm text-awb-text"
          style={{ borderRadius: "var(--awb-radius)" }}
        >
          <input
            id={inputId}
            type="checkbox"
            checked={Boolean(value)}
            onChange={(e) =>
              setValues((prev) => ({
                ...prev,
                [field.field_id]: e.target.checked,
              }))
            }
            className="h-4 w-4 accent-awb-primary"
          />
          <span>{fieldLabel}</span>
        </label>
      );
    }

    if (field.field_type === "select") {
      const selectOptions = getSelectOptions(field);
      return (
        <div key={field.field_id} className="space-y-1">
          <label
            htmlFor={inputId}
            className="block text-xs font-medium text-awb-muted"
          >
            {fieldLabel}
          </label>
          <select
            id={inputId}
            value={String(value)}
            onChange={(e) =>
              setValues((prev) => ({
                ...prev,
                [field.field_id]: e.target.value,
              }))
            }
            className="w-full border border-awb-border bg-awb-bg px-3 py-2 text-sm text-awb-text focus:outline-none focus:ring-2 focus:ring-awb-primary"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            {selectOptions.map((opt, idx) => (
              <option key={`${opt}-${idx}`} value={opt}>
                {getSelectOptionLabel(field, opt, idx, locale)}
              </option>
            ))}
          </select>
        </div>
      );
    }

    if (field.field_type === "textarea") {
      return (
        <div key={field.field_id} className="space-y-1 sm:col-span-2">
          <label
            htmlFor={inputId}
            className="block text-xs font-medium text-awb-muted"
          >
            {fieldLabel}
          </label>
          <textarea
            id={inputId}
            rows={3}
            value={String(value)}
            onChange={(e) =>
              setValues((prev) => ({
                ...prev,
                [field.field_id]: e.target.value,
              }))
            }
            placeholder={placeholder}
            className="w-full border border-awb-border bg-awb-bg p-3 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
            style={{ borderRadius: "var(--awb-radius)" }}
          />
        </div>
      );
    }

    return (
      <div key={field.field_id} className="space-y-1">
        <label
          htmlFor={inputId}
          className="block text-xs font-medium text-awb-muted"
        >
          {fieldLabel}
          {field.unit ? ` (${field.unit})` : ""}
        </label>
        <input
          id={inputId}
          type={field.field_type === "number" ? "number" : "text"}
          min={field.min_value ?? undefined}
          max={field.max_value ?? undefined}
          value={String(value)}
          onChange={(e) =>
            setValues((prev) => ({
              ...prev,
              [field.field_id]: e.target.value,
            }))
          }
          placeholder={placeholder}
          className="w-full border border-awb-border bg-awb-bg px-3 py-2 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
          style={{ borderRadius: "var(--awb-radius)" }}
        />
      </div>
    );
  };

  const renderFieldSet = (
    sidePrefix: "a" | "b",
    values: Record<string, string | number | boolean>,
    setValues: (
      updater: (
        prev: Record<string, string | number | boolean>,
      ) => Record<string, string | number | boolean>,
    ) => void,
    freeText: string,
    setFreeText: (val: string) => void,
  ) => {
    if (schemaFields.length === 0) {
      return (
        <textarea
          rows={3}
          value={freeText}
          onChange={(e) => setFreeText(e.target.value)}
          placeholder={
            exampleText ||
            (webEnrichmentEnabled
              ? t(spec, locale, "smart_input_placeholder")
              : t(spec, locale, "decision_placeholder"))
          }
          aria-label={title || t(spec, locale, "decision_placeholder")}
          className="w-full border border-awb-border bg-awb-bg p-3 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
          style={{ borderRadius: "var(--awb-radius)" }}
        />
      );
    }

    return (
      <div className="grid gap-3 sm:grid-cols-2">
        {schemaFields.map((field) =>
          renderFieldInput(field, sidePrefix, values, setValues),
        )}
      </div>
    );
  };

  const renderGlobalScoreCard = (
    globalScore: GlobalDecisionScore,
    headingLabel: string,
    verdictAns?: DecisionAnswerResult,
    verdictQuestion?: DecisionQuestionSpec,
  ) => {
    const globalStyle = SEMAPHORE_STYLES[globalScore.semaphore];
    const topVerdictOpt = resolveVerdictOption(verdictAns);
    const verdictLabel = verdictAns
      ? (topVerdictOpt
          ? formatOptionLabel(topVerdictOpt, verdictQuestion, locale)
          : verdictAns.winning_option)
      : null;

    return (
      <div
        className="flex flex-wrap items-center justify-between gap-4 border border-awb-border bg-awb-bg p-5"
        style={{ borderRadius: "var(--awb-radius)" }}
      >
        <div className="flex items-center gap-4">
          <RadialScoreGauge
            percentage={globalScore.percentage}
            semaphore={globalScore.semaphore}
          />
          <div className="space-y-1">
            <p className="text-[11px] font-bold uppercase tracking-wider text-awb-muted">
              {headingLabel}
            </p>
            {verdictLabel ? (
              <p className="font-heading text-xl font-extrabold text-awb-text">
                {verdictLabel}
              </p>
            ) : (
              <p className="font-heading text-xl font-extrabold text-awb-text">
                {semaphoreLabel(globalScore.semaphore, locale)}
              </p>
            )}
            <p className="text-xs text-awb-muted">
              {globalScore.criteria_count}{" "}
              {locale === "es" ? "criterios evaluados" : "criteria scored"}
            </p>
          </div>
        </div>
        <span
          className={`inline-flex items-center gap-1.5 rounded-full border px-3 py-1 text-xs font-semibold ${globalStyle.badgeClass}`}
        >
          <span>{globalStyle.dot}</span>
          <span>{semaphoreLabel(globalScore.semaphore, locale)}</span>
        </span>
      </div>
    );
  };

  const renderCriterionBody = (
    ans: DecisionAnswerResult,
    question: DecisionQuestionSpec | undefined,
  ) => {
    const style = SEMAPHORE_STYLES[ans.semaphore];
    const pct = Math.round(ans.normalized_score * 100);
    return (
      <div className="space-y-2.5">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <span
            className={`inline-flex items-center gap-1 rounded-full border px-2.5 py-0.5 text-xs font-semibold ${style.badgeClass}`}
          >
            <span>{style.dot}</span>
            <span>{semaphoreLabel(ans.semaphore, locale)}</span>
          </span>
          <span className="text-xs font-semibold text-awb-text">{pct}%</span>
        </div>

        <div
          className="h-2 w-full overflow-hidden bg-black/15"
          style={{ borderRadius: "var(--awb-radius)" }}
        >
          <div
            className={`h-full transition-all duration-300 ${style.barClass}`}
            style={{ width: `${Math.max(5, Math.min(100, pct))}%` }}
          />
        </div>

        {ans.probabilities.length > 0 && (
          <ul className="space-y-1">
            {ans.probabilities.map((opt) => (
              <li
                key={opt.option_id}
                className="flex items-center justify-between gap-2 text-xs text-awb-text/90"
              >
                <span className="truncate">
                  {formatOptionLabel(opt, question, locale)}
                </span>
                <span className="font-mono text-awb-muted">
                  {Math.round(opt.probability * 100)}%
                </span>
              </li>
            ))}
          </ul>
        )}
      </div>
    );
  };

  const renderSourcesAccordion = (
    summary: string | null | undefined,
    sources: RetrievedWebSource[] | undefined,
    headingPrefix = "",
  ) => {
    if (!summary && (!sources || sources.length === 0)) return null;
    return (
      <details
        className="border border-awb-border bg-awb-bg/70 p-3.5"
        style={{ borderRadius: "var(--awb-radius)" }}
      >
        <summary className="cursor-pointer text-xs font-semibold text-awb-text">
          {headingPrefix ? `${headingPrefix} · ` : ""}
          {t(spec, locale, "sources_accordion_label")} ({sources?.length ?? 0})
        </summary>
        <div className="mt-3 space-y-2.5 text-xs text-awb-muted">
          {summary && (
            <p className="whitespace-pre-line rounded-lg border border-awb-border bg-awb-surface p-2.5 text-awb-text/90">
              {summary}
            </p>
          )}
          {sources && sources.length > 0 && (
            <ul className="space-y-1.5">
              {sources
                .filter((src) => src.url.startsWith("https://"))
                .map((src) => (
                <li key={`${src.mode}-${src.url}`} className="flex items-center justify-between gap-2">
                  <a
                    href={src.url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="truncate font-medium text-awb-accent underline underline-offset-4"
                  >
                    {src.title || src.url}
                  </a>
                  <span className="shrink-0 rounded-full border border-awb-border px-2 py-0.5 text-[10px] uppercase">
                    {src.mode === "url_fetch" ? "URL" : "Search"}
                  </span>
                </li>
              ))}
            </ul>
          )}
        </div>
      </details>
    );
  };

  const roleOf = (qid: string): DecisionCriterionRole =>
    questionById.get(qid)?.criterion_role ?? "component";

  const hasComparisonAnswers = Boolean(
    result?.comparison_decision_answers &&
      Object.keys(result.comparison_decision_answers).length > 0,
  );
  const scoreAPct = Math.round(
    result?.global_score?.percentage ??
      computeAverageNormalizedScore(result?.decision_answers) * 100,
  );
  const scoreBPct = Math.round(
    result?.comparison_global_score?.percentage ??
      computeAverageNormalizedScore(result?.comparison_decision_answers) * 100,
  );

  const answersList = Object.values(result?.decision_answers ?? {});
  const verdictAnswerA = answersList.find((a) => roleOf(a.question_id) === "verdict");
  const verdictAnswerB = hasComparisonAnswers
    ? Object.values(result?.comparison_decision_answers ?? {}).find(
        (a) => roleOf(a.question_id) === "verdict",
      )
    : undefined;
  const alertAnswers = answersList.filter((a) => roleOf(a.question_id) === "alert");
  const triggeredAlertsA = alertAnswers.filter(
    (a) => a.winning_option.toLowerCase() === "true",
  );
  const componentAnswers = answersList.filter(
    (a) => roleOf(a.question_id) === "component",
  );

  return (
    <div className="awb-surface-card space-y-5 p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="space-y-1">
          {title && <h3 className="font-heading text-xl font-bold">{title}</h3>}
          {webEnrichmentEnabled && (
            <div className="flex flex-wrap items-center gap-1.5">
              {hasUrlFetch && (
                <span className="awb-badge-accent px-2 py-0.5 text-[11px] font-medium">
                  {t(spec, locale, "url_fetch_badge")}
                </span>
              )}
              {hasWebSearch && (
                <span className="awb-badge-accent px-2 py-0.5 text-[11px] font-medium">
                  {t(spec, locale, "web_search_badge")}
                </span>
              )}
            </div>
          )}
        </div>

        {supportsComparison && (
          <div
            className="flex items-center gap-1.5"
            role="group"
            aria-label={t(spec, locale, "compare_mode_ab")}
          >
            <button
              type="button"
              aria-pressed={!compareMode}
              onClick={() => setCompareMode(false)}
              className={`border px-3 py-1 text-xs font-semibold transition ${
                !compareMode
                  ? "awb-pill-active"
                  : "border-awb-border text-awb-muted hover:text-awb-text"
              }`}
              style={
                !compareMode
                  ? {
                      backgroundColor: "var(--awb-active-bg)",
                      color: "var(--awb-active-text)",
                      borderColor: "var(--awb-active-bg)",
                      borderRadius: "var(--awb-radius)",
                    }
                  : { borderRadius: "var(--awb-radius)" }
              }
            >
              {t(spec, locale, "compare_mode_single")}
            </button>
            <button
              type="button"
              aria-pressed={compareMode}
              onClick={() => setCompareMode(true)}
              className={`border px-3 py-1 text-xs font-semibold transition ${
                compareMode
                  ? "awb-pill-active"
                  : "border-awb-border text-awb-muted hover:text-awb-text"
              }`}
              style={
                compareMode
                  ? {
                      backgroundColor: "var(--awb-active-bg)",
                      color: "var(--awb-active-text)",
                      borderColor: "var(--awb-active-bg)",
                      borderRadius: "var(--awb-radius)",
                    }
                  : { borderRadius: "var(--awb-radius)" }
              }
            >
              {t(spec, locale, "compare_mode_ab")}
            </button>
          </div>
        )}
      </div>

      <form onSubmit={(e) => void handleEvaluate(e)} className="space-y-4">
        {compareMode ? (
          <div className="grid gap-4 lg:grid-cols-2">
            <fieldset
              className="space-y-3 border border-awb-border bg-awb-bg/40 p-4"
              style={{ borderRadius: "var(--awb-radius)" }}
            >
              <legend className="px-1.5 text-xs font-bold uppercase tracking-wide text-awb-accent">
                {labelA}
              </legend>
              {renderFieldSet("a", valuesA, setValuesA, freeTextA, setFreeTextA)}
            </fieldset>

            <fieldset
              className="space-y-3 border border-awb-border bg-awb-bg/40 p-4"
              style={{ borderRadius: "var(--awb-radius)" }}
            >
              <legend className="px-1.5 text-xs font-bold uppercase tracking-wide text-awb-primary">
                {labelB}
              </legend>
              {renderFieldSet("b", valuesB, setValuesB, freeTextB, setFreeTextB)}
            </fieldset>
          </div>
        ) : (
          renderFieldSet("a", valuesA, setValuesA, freeTextA, setFreeTextA)
        )}

        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex flex-wrap items-center gap-2">
            <button
              type="submit"
              disabled={submitting}
              className="awb-btn-primary inline-flex items-center gap-2 px-4 py-2 text-sm font-semibold disabled:opacity-60"
            >
              {submitting && (
                <svg
                  className="h-4 w-4 animate-spin"
                  viewBox="0 0 24 24"
                  fill="none"
                  aria-hidden="true"
                >
                  <circle
                    cx="12"
                    cy="12"
                    r="10"
                    stroke="currentColor"
                    strokeWidth="3"
                    className="opacity-25"
                  />
                  <path
                    fill="currentColor"
                    d="M4 12a8 8 0 018-8v3a5 5 0 00-5 5H4z"
                    className="opacity-90"
                  />
                </svg>
              )}
              <span>
                {submitting ? t(spec, locale, "thinking_label") : submitLabel}
              </span>
            </button>

            {exampleText && (
              <button
                type="button"
                onClick={applyExample}
                className="border border-awb-border px-3 py-2 text-xs font-medium text-awb-text hover:opacity-80"
                style={{ borderRadius: "var(--awb-radius)" }}
              >
                {t(spec, locale, "load_example")}
              </button>
            )}
          </div>
        </div>
        <p className="text-[11px] leading-relaxed text-awb-muted">
          {t(spec, locale, "ai_inline_notice")}{" "}
          {onOpenLegal && (
            <button
              type="button"
              onClick={onOpenLegal}
              className="text-awb-accent underline underline-offset-4 hover:opacity-80"
            >
              {t(spec, locale, "footer_legal_link")}
            </button>
          )}
        </p>
      </form>

      {submitting && (
        <div
          role="status"
          aria-live="polite"
          className="flex items-center gap-3 border border-awb-border bg-awb-bg/70 p-4"
          style={{ borderRadius: "var(--awb-radius)" }}
        >
          <svg
            className="h-5 w-5 shrink-0 animate-spin text-awb-primary"
            viewBox="0 0 24 24"
            fill="none"
            aria-hidden="true"
          >
            <circle
              cx="12"
              cy="12"
              r="10"
              stroke="currentColor"
              strokeWidth="3"
              className="opacity-20"
            />
            <path
              fill="currentColor"
              d="M4 12a8 8 0 018-8v3a5 5 0 00-5 5H4z"
              className="opacity-90"
            />
          </svg>
          <div className="space-y-0.5">
            <p className="text-sm font-semibold text-awb-text">
              {t(spec, locale, "thinking_label")}
            </p>
            <p className="text-xs text-awb-muted">
              {t(spec, locale, "evaluating")}
            </p>
          </div>
        </div>
      )}

      {errorMsg && (
        <p role="alert" className="text-sm text-rose-500">
          {errorMsg}
        </p>
      )}

      {result && !result.decision_answers && result.generated_text && (
        <div
          role="status"
          aria-live="polite"
          className="border border-amber-500/40 bg-amber-500/10 p-4 text-sm text-awb-text"
          style={{ borderRadius: "var(--awb-radius)" }}
        >
          {result.generated_text}
        </div>
      )}

      {result?.decision_answers && (
        <div className="space-y-4" aria-live="polite">
          {hasComparisonAnswers && result.comparison_winner ? (
            <div className="space-y-3">
              <div
                className="flex flex-wrap items-center justify-between gap-3 border border-awb-border bg-awb-bg/70 p-4"
                style={{ borderRadius: "var(--awb-radius)" }}
              >
                <div className="text-sm font-bold">
                  {(() => {
                    const winner = resolveComparisonWinner(
                      result.comparison_winner,
                    );
                    if (winner === "tie") return t(spec, locale, "winner_tie");
                    if (winner === "a") return `${t(spec, locale, "winner_a")} ${labelA}`;
                    return `${t(spec, locale, "winner_b")} ${labelB}`;
                  })()}
                </div>
                <div className="flex items-center gap-3 text-xs font-semibold">
                  <span className="awb-badge-accent px-2.5 py-1">
                    {labelA}: {scoreAPct}%
                  </span>
                  <span className="awb-badge-accent px-2.5 py-1">
                    {labelB}: {scoreBPct}%
                  </span>
                </div>
              </div>

              {(result.global_score || result.comparison_global_score) && (
                <div className="grid gap-3 md:grid-cols-2">
                  {result.global_score &&
                    renderGlobalScoreCard(
                      result.global_score,
                      `${labelA} · ${t(spec, locale, "verdict_label")}`,
                      verdictAnswerA,
                      verdictAnswerA ? questionById.get(verdictAnswerA.question_id) : undefined,
                    )}
                  {result.comparison_global_score &&
                    renderGlobalScoreCard(
                      result.comparison_global_score,
                      `${labelB} · ${t(spec, locale, "verdict_label")}`,
                      verdictAnswerB,
                      verdictAnswerB ? questionById.get(verdictAnswerB.question_id) : undefined,
                    )}
                </div>
              )}
            </div>
          ) : (
            result.global_score &&
            renderGlobalScoreCard(
              result.global_score,
              verdictAnswerA
                ? t(spec, locale, "verdict_label")
                : locale === "es"
                  ? "Score Global Ponderado"
                  : "Weighted Global Score",
              verdictAnswerA,
              verdictAnswerA ? questionById.get(verdictAnswerA.question_id) : undefined,
            )
          )}

          {alertAnswers.length > 0 && (
            <div
              className="space-y-2 border border-awb-border bg-awb-bg/50 p-4"
              style={{ borderRadius: "var(--awb-radius)" }}
            >
              <p className="text-xs font-bold uppercase tracking-wider text-awb-muted">
                {t(spec, locale, "alerts_label")}
              </p>
              {triggeredAlertsA.length === 0 ? (
                <p className="text-xs font-medium text-emerald-500">
                  ✓ {t(spec, locale, "no_alerts_detected")}
                </p>
              ) : (
                <div className="flex flex-wrap gap-2">
                  {triggeredAlertsA.map((al) => (
                    <span
                      key={al.question_id}
                      className="inline-flex items-center gap-1.5 rounded-full border border-rose-500/40 bg-rose-500/15 px-3 py-1 text-xs font-semibold text-rose-500"
                    >
                      ⚠ {formatCriterionLabel(al.question_id, questionById.get(al.question_id), locale)}
                    </span>
                  ))}
                </div>
              )}
            </div>
          )}

          {componentAnswers.length > 0 && (
            <div className="space-y-2.5">
              {alertAnswers.length > 0 || verdictAnswerA ? (
                <p className="text-xs font-bold uppercase tracking-wider text-awb-muted">
                  {t(spec, locale, "components_label")}
                </p>
              ) : null}
              <div className="grid gap-4 md:grid-cols-2">
                {componentAnswers.map((ansA) => {
                  const question = questionById.get(ansA.question_id);
                  const criterionTitle = formatCriterionLabel(
                    ansA.question_id,
                    question,
                    locale,
                  );
                  const ansB = result.comparison_decision_answers?.[ansA.question_id];

                  return (
                    <article
                      key={ansA.question_id}
                      className="space-y-3 border border-awb-border bg-awb-bg/60 p-4"
                      style={{ borderRadius: "var(--awb-radius)" }}
                    >
                      <h4 className="text-sm font-semibold">{criterionTitle}</h4>

                      {ansB ? (
                        <div className="grid gap-3 sm:grid-cols-2">
                          <div className="space-y-2 border-t border-awb-border/60 pt-2">
                            <p className="text-xs font-bold text-awb-accent">
                              {labelA}
                            </p>
                            {renderCriterionBody(ansA, question)}
                          </div>
                          <div className="space-y-2 border-t border-awb-border/60 pt-2">
                            <p className="text-xs font-bold text-awb-primary">
                              {labelB}
                            </p>
                            {renderCriterionBody(ansB, question)}
                          </div>
                        </div>
                      ) : (
                        renderCriterionBody(ansA, question)
                      )}
                    </article>
                  );
                })}
              </div>
            </div>
          )}

          {renderSourcesAccordion(
            result.extracted_summary,
            result.retrieved_sources,
            hasComparisonAnswers ? labelA : "",
          )}
          {hasComparisonAnswers &&
            renderSourcesAccordion(
              result.comparison_extracted_summary,
              result.comparison_retrieved_sources,
              labelB,
            )}
        </div>
      )}
    </div>
  );
}
