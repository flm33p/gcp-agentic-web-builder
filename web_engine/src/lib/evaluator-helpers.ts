import type {
  DecisionAnswerResult,
  DecisionOptionProbability,
  DecisionQuestionSpec,
  EvaluatorInputField,
  LocaleCode,
} from "../types/openapi.ts";

export function humanizeIdentifier(raw: string): string {
  const cleaned = raw
    .trim()
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ");
  if (!cleaned) return "";
  return cleaned
    .split(" ")
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1))
    .join(" ");
}

export function formatCriterionLabel(
  questionId: string,
  question: DecisionQuestionSpec | undefined,
  locale: LocaleCode,
): string {
  if (question) {
    const localized =
      locale === "es"
        ? question.title_es?.trim() || question.title_en?.trim()
        : question.title_en?.trim() || question.title_es?.trim();
    if (localized) {
      return localized;
    }
  }
  return humanizeIdentifier(questionId);
}

export function formatOptionLabel(
  opt: DecisionOptionProbability,
  question: DecisionQuestionSpec | undefined,
  locale: LocaleCode,
): string {
  const optId = (opt.option_id ?? "").trim();
  const lowered = optId.toLowerCase();

  if (question?.type === "noul") {
    if (lowered === "true") {
      const base = locale === "es" ? "Sí" : "Yes";
      return question.noul_true_description
        ? `${base} — ${question.noul_true_description}`
        : base;
    }
    if (lowered === "false") {
      const base = "No";
      return question.noul_false_description
        ? `${base} — ${question.noul_false_description}`
        : base;
    }
  }

  if (question?.type === "choice" && question.choice_criteria) {
    const desc = question.choice_criteria[optId];
    if (desc && desc.trim()) {
      return desc.trim();
    }
  }

  if (question?.type === "score" && Array.isArray(question.score_criteria)) {
    const idx = Number.parseInt(optId, 10);
    if (
      Number.isFinite(idx) &&
      idx >= 0 &&
      idx < question.score_criteria.length
    ) {
      return question.score_criteria[idx];
    }
  }

  if (opt.label && opt.label.trim()) {
    return opt.label.trim();
  }
  return humanizeIdentifier(optId);
}

export function buildInitialFieldValues(
  fields: EvaluatorInputField[],
): Record<string, string | number | boolean> {
  const initial: Record<string, string | number | boolean> = {};
  for (const field of fields) {
    if (field.field_type === "boolean") {
      initial[field.field_id] = false;
    } else if (field.field_type === "select") {
      initial[field.field_id] = field.options[0] ?? "";
    } else {
      initial[field.field_id] = "";
    }
  }
  return initial;
}

export function buildEvaluationPayloadText(
  fields: EvaluatorInputField[],
  values: Record<string, string | number | boolean>,
  freeText: string,
  locale: LocaleCode,
): { inputText: string; structuredInputs: Record<string, unknown> } {
  if (fields.length === 0) {
    return {
      inputText: freeText.trim(),
      structuredInputs: {},
    };
  }

  const lines: string[] = [];
  const structuredInputs: Record<string, unknown> = {};

  for (const field of fields) {
    const label =
      locale === "es"
        ? field.label_es || field.label_en
        : field.label_en || field.label_es;
    const rawVal = values[field.field_id];

    if (field.field_type === "boolean") {
      const boolVal = Boolean(rawVal);
      structuredInputs[field.field_id] = boolVal;
      lines.push(`${label}: ${boolVal ? (locale === "es" ? "Sí" : "Yes") : "No"}`);
      continue;
    }

    if (field.field_type === "number") {
      const strVal = String(rawVal ?? "").trim();
      if (!strVal) continue;
      const numVal = Number(strVal);
      if (Number.isFinite(numVal)) {
        structuredInputs[field.field_id] = numVal;
        lines.push(`${label}: ${numVal}${field.unit ? ` ${field.unit}` : ""}`);
      } else {
        structuredInputs[field.field_id] = strVal;
        lines.push(`${label}: ${strVal}`);
      }
      continue;
    }

    const textVal = String(rawVal ?? "").trim();
    if (!textVal) continue;
    structuredInputs[field.field_id] = textVal;
    lines.push(`${label}: ${textVal}`);
  }

  if (freeText.trim()) {
    lines.push(freeText.trim());
  }

  return {
    inputText: lines.join("\n").trim(),
    structuredInputs,
  };
}

export function computeAverageNormalizedScore(
  answers: Record<string, DecisionAnswerResult> | null | undefined,
): number {
  if (!answers) return 0;
  const values = Object.values(answers);
  if (values.length === 0) return 0;
  const total = values.reduce((acc, item) => acc + (item.normalized_score ?? 0), 0);
  return total / values.length;
}
