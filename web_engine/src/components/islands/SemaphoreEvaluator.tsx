import { type FormEvent, useMemo, useState } from "react";
import type {
  ComponentSpec,
  DecisionAnswerResult,
  DecisionQuestionSpec,
  EvaluatorInputField,
  InferenceBinding,
  LocaleCode,
  SemaphoreLevel,
  SiteSpec,
  VisitorAIActionResponse,
} from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import {
  buildEvaluationPayloadText,
  buildInitialFieldValues,
  computeAverageNormalizedScore,
  formatCriterionLabel,
  formatOptionLabel,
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
}

const SEMAPHORE_STYLES: Record<
  SemaphoreLevel,
  { dot: string; badgeClass: string; barClass: string }
> = {
  strong: {
    dot: "●",
    badgeClass: "bg-emerald-500/15 text-emerald-400 border-emerald-500/40",
    barClass: "bg-emerald-500",
  },
  medium: {
    dot: "●",
    badgeClass: "bg-amber-500/15 text-amber-400 border-amber-500/40",
    barClass: "bg-amber-500",
  },
  weak: {
    dot: "●",
    badgeClass: "bg-rose-500/15 text-rose-400 border-rose-500/40",
    barClass: "bg-rose-500",
  },
};

export function SemaphoreEvaluator({
  siteId,
  widgetId,
  title,
  locale,
  spec,
  component,
  binding,
  sampleInput,
}: SemaphoreEvaluatorProps) {
  const schema =
    component?.evaluator_input_schema ?? binding?.evaluator_input_schema ?? null;
  const schemaFields = useMemo(() => schema?.fields ?? [], [schema]);
  const supportsComparison = Boolean(schema?.supports_comparison);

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
        return;
      }
    }
    setFreeTextA(exampleText);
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
    try {
      const client = new DataPlaneClient({ baseUrl: "", allowFallback: false });
      const res = await client.runVisitorAIAction(siteId, {
        widget_id: widgetId,
        locale,
        input_text: payloadA.inputText,
        structured_inputs: payloadA.structuredInputs,
        comparison_input_text: payloadB ? payloadB.inputText : undefined,
        comparison_structured_inputs: payloadB
          ? payloadB.structuredInputs
          : undefined,
        decision_questions:
          binding?.decision_questions && binding.decision_questions.length > 0
            ? binding.decision_questions
            : undefined,
      });
      setResult(res);
    } catch (err) {
      setErrorMsg(
        err instanceof Error
          ? err.message
          : locale === "es"
            ? "No se pudo completar la evaluación."
            : "Evaluation failed.",
      );
    } finally {
      setSubmitting(false);
    }
  };

  const renderFieldSet = (
    prefix: "a" | "b",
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
          placeholder={t(spec, locale, "decision_placeholder")}
          aria-label={prefix === "a" ? labelA : labelB}
          className="w-full border border-refero-border bg-refero-bg p-3 text-sm text-refero-text placeholder:text-refero-muted focus:outline-none focus:ring-2 focus:ring-refero-primary"
          style={{ borderRadius: "var(--refero-radius)" }}
        />
      );
    }

    return (
      <div className="space-y-3">
        {schemaFields.map((field: EvaluatorInputField) => {
          const inputId = `${widgetId}-${prefix}-${field.field_id}`;
          const label =
            locale === "es"
              ? field.label_es || field.label_en
              : field.label_en || field.label_es;
          const placeholder =
            locale === "es"
              ? field.placeholder_es || field.placeholder_en
              : field.placeholder_en || field.placeholder_es;
          const currentValue = values[field.field_id];

          if (field.field_type === "boolean") {
            return (
              <label
                key={inputId}
                htmlFor={inputId}
                className="flex cursor-pointer items-center justify-between gap-3 border border-refero-border bg-refero-bg/60 px-3 py-2 text-sm"
                style={{ borderRadius: "var(--refero-radius)" }}
              >
                <span className="font-medium text-refero-text">{label}</span>
                <input
                  id={inputId}
                  type="checkbox"
                  checked={Boolean(currentValue)}
                  onChange={(e) =>
                    setValues((prev) => ({
                      ...prev,
                      [field.field_id]: e.target.checked,
                    }))
                  }
                  className="h-4 w-4 accent-refero-primary"
                />
              </label>
            );
          }

          if (field.field_type === "select" && field.options.length > 0) {
            return (
              <div key={inputId} className="space-y-1">
                <label
                  htmlFor={inputId}
                  className="block text-xs font-semibold text-refero-text"
                >
                  {label}
                </label>
                <select
                  id={inputId}
                  value={String(currentValue ?? field.options[0] ?? "")}
                  onChange={(e) =>
                    setValues((prev) => ({
                      ...prev,
                      [field.field_id]: e.target.value,
                    }))
                  }
                  className="w-full border border-refero-border bg-refero-bg px-3 py-2 text-sm text-refero-text focus:outline-none focus:ring-2 focus:ring-refero-primary"
                  style={{ borderRadius: "var(--refero-radius)" }}
                >
                  {field.options.map((opt) => (
                    <option key={opt} value={opt}>
                      {opt}
                    </option>
                  ))}
                </select>
              </div>
            );
          }

          if (field.field_type === "textarea") {
            return (
              <div key={inputId} className="space-y-1">
                <label
                  htmlFor={inputId}
                  className="block text-xs font-semibold text-refero-text"
                >
                  {label}
                </label>
                <textarea
                  id={inputId}
                  rows={3}
                  value={String(currentValue ?? "")}
                  onChange={(e) =>
                    setValues((prev) => ({
                      ...prev,
                      [field.field_id]: e.target.value,
                    }))
                  }
                  placeholder={placeholder}
                  required={field.required}
                  className="w-full border border-refero-border bg-refero-bg p-3 text-sm text-refero-text placeholder:text-refero-muted focus:outline-none focus:ring-2 focus:ring-refero-primary"
                  style={{ borderRadius: "var(--refero-radius)" }}
                />
              </div>
            );
          }

          return (
            <div key={inputId} className="space-y-1">
              <label
                htmlFor={inputId}
                className="block text-xs font-semibold text-refero-text"
              >
                {label}
                {field.unit ? (
                  <span className="ml-1 text-refero-muted">({field.unit})</span>
                ) : null}
              </label>
              <input
                id={inputId}
                type={field.field_type === "number" ? "number" : "text"}
                value={String(currentValue ?? "")}
                min={field.min_value ?? undefined}
                max={field.max_value ?? undefined}
                onChange={(e) =>
                  setValues((prev) => ({
                    ...prev,
                    [field.field_id]: e.target.value,
                  }))
                }
                placeholder={placeholder}
                required={field.required}
                className="w-full border border-refero-border bg-refero-bg px-3 py-2 text-sm text-refero-text placeholder:text-refero-muted focus:outline-none focus:ring-2 focus:ring-refero-primary"
                style={{ borderRadius: "var(--refero-radius)" }}
              />
            </div>
          );
        })}
      </div>
    );
  };

  const renderCriterionBody = (
    ans: DecisionAnswerResult,
    question: DecisionQuestionSpec | undefined,
  ) => {
    const style = SEMAPHORE_STYLES[ans.semaphore];
    return (
      <div className="space-y-2.5">
        <div className="flex items-center justify-between gap-2">
          <span
            className={`inline-flex items-center gap-1.5 border px-2.5 py-0.5 text-xs font-bold ${style.badgeClass}`}
            style={{ borderRadius: "var(--refero-radius)" }}
          >
            <span aria-hidden="true">{style.dot}</span>
            <span>
              {semaphoreLabel(ans.semaphore, locale)} (
              {Math.round(ans.confidence * 100)}%)
            </span>
          </span>
        </div>

        <div className="space-y-2">
          {ans.probabilities.map((opt) => {
            const pct = Math.round(opt.probability * 100);
            const optionLabel = formatOptionLabel(opt, question, locale);
            return (
              <div key={opt.option_id} className="space-y-1">
                <div className="flex justify-between gap-2 text-xs">
                  <span>{optionLabel}</span>
                  <span className="font-mono">{pct}%</span>
                </div>
                <div className="h-2 w-full overflow-hidden rounded-full bg-slate-800/35">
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
  };

  const hasComparisonAnswers = Boolean(
    result?.comparison_decision_answers &&
      Object.keys(result.comparison_decision_answers).length > 0,
  );
  const scoreAPct = Math.round(
    computeAverageNormalizedScore(result?.decision_answers) * 100,
  );
  const scoreBPct = Math.round(
    computeAverageNormalizedScore(result?.comparison_decision_answers) * 100,
  );

  return (
    <div className="refero-surface-card space-y-5 p-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        {title && <h3 className="text-lg font-semibold">{title}</h3>}

        {supportsComparison && (
          <div
            role="group"
            aria-label={t(spec, locale, "compare_mode_ab")}
            className="inline-flex items-center gap-1 border border-refero-border bg-refero-bg/60 p-1"
            style={{ borderRadius: "var(--refero-radius)" }}
          >
            <button
              type="button"
              aria-pressed={!compareMode}
              onClick={() => setCompareMode(false)}
              className={`px-3 py-1 text-xs font-semibold transition ${
                !compareMode ? "refero-pill-active" : "text-refero-text/80"
              }`}
              style={
                !compareMode
                  ? {
                      backgroundColor: "var(--refero-active-bg)",
                      color: "var(--refero-active-text)",
                      borderRadius: "var(--refero-radius)",
                    }
                  : { borderRadius: "var(--refero-radius)" }
              }
            >
              {t(spec, locale, "compare_mode_single")}
            </button>
            <button
              type="button"
              aria-pressed={compareMode}
              onClick={() => setCompareMode(true)}
              className={`px-3 py-1 text-xs font-semibold transition ${
                compareMode ? "refero-pill-active" : "text-refero-text/80"
              }`}
              style={
                compareMode
                  ? {
                      backgroundColor: "var(--refero-active-bg)",
                      color: "var(--refero-active-text)",
                      borderRadius: "var(--refero-radius)",
                    }
                  : { borderRadius: "var(--refero-radius)" }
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
              className="space-y-3 border border-refero-border bg-refero-bg/40 p-4"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              <legend className="px-1.5 text-xs font-bold uppercase tracking-wide text-refero-accent">
                {labelA}
              </legend>
              {renderFieldSet("a", valuesA, setValuesA, freeTextA, setFreeTextA)}
            </fieldset>

            <fieldset
              className="space-y-3 border border-refero-border bg-refero-bg/40 p-4"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              <legend className="px-1.5 text-xs font-bold uppercase tracking-wide text-refero-primary">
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
              className="refero-btn-primary px-4 py-2 text-sm font-semibold disabled:opacity-60"
            >
              {submitting ? t(spec, locale, "evaluating") : submitLabel}
            </button>

            {exampleText && (
              <button
                type="button"
                onClick={applyExample}
                className="border border-refero-border px-3 py-2 text-xs font-medium text-refero-text hover:opacity-80"
                style={{ borderRadius: "var(--refero-radius)" }}
              >
                {t(spec, locale, "load_example")}
              </button>
            )}
          </div>
        </div>
      </form>

      {errorMsg && (
        <p role="alert" className="text-sm text-rose-400">
          {errorMsg}
        </p>
      )}

      {result?.decision_answers && (
        <div className="space-y-4" aria-live="polite">
          {hasComparisonAnswers && result.comparison_winner && (
            <div
              className="flex flex-wrap items-center justify-between gap-3 border border-refero-border bg-refero-bg/70 p-4"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              <div className="text-sm font-bold">
                {result.comparison_winner === "tie"
                  ? t(spec, locale, "winner_tie")
                  : result.comparison_winner === "a"
                    ? `${t(spec, locale, "winner_a")} ${labelA}`
                    : `${t(spec, locale, "winner_b")} ${labelB}`}
              </div>
              <div className="flex items-center gap-3 text-xs font-semibold">
                <span className="refero-badge-accent px-2.5 py-1">
                  {labelA}: {scoreAPct}%
                </span>
                <span className="refero-badge-accent px-2.5 py-1">
                  {labelB}: {scoreBPct}%
                </span>
              </div>
            </div>
          )}

          <div className="grid gap-4 md:grid-cols-2">
            {Object.values(result.decision_answers).map((ansA) => {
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
                  className="space-y-3 border border-refero-border bg-refero-bg/60 p-4"
                  style={{ borderRadius: "var(--refero-radius)" }}
                >
                  <h4 className="text-sm font-semibold">{criterionTitle}</h4>

                  {ansB ? (
                    <div className="grid gap-3 sm:grid-cols-2">
                      <div className="space-y-2 border-t border-refero-border/60 pt-2">
                        <p className="text-xs font-bold text-refero-accent">
                          {labelA}
                        </p>
                        {renderCriterionBody(ansA, question)}
                      </div>
                      <div className="space-y-2 border-t border-refero-border/60 pt-2">
                        <p className="text-xs font-bold text-refero-primary">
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
    </div>
  );
}
