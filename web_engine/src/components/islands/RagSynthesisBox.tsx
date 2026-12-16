import { type FormEvent, useEffect, useRef, useState } from "react";
import type {
  ComponentSpec,
  InferenceBinding,
  LocaleCode,
  SiteSpec,
  VisitorAIActionResponse,
} from "../../types/openapi.ts";
import {
  DataPlaneClient,
  formatAIActionError,
  sendVisitorEvent,
} from "../../lib/api-client.ts";
import { t } from "../../lib/i18n.ts";
import {
  compileLatexToPdf,
  extractCleanLatex,
  looksLikeLatexDocument,
  validateClientLatexSafety,
} from "../../lib/latex-wasm.ts";
import { parseMarkdownBlocks } from "../../lib/markdown.ts";
import { MarkdownBlocksView } from "./MarkdownBlocksView.tsx";
import {
  EuAiActNotice,
  RetrievedWebSourcesList,
  SpinnerIcon,
} from "./shared-ai-ui.tsx";

export interface RagSynthesisBoxProps {
  siteId: string;
  widgetId: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  component?: ComponentSpec;
  binding?: InferenceBinding;
  prefillPrompt?: string;
  onOpenLegal?: () => void;
}

export function RagSynthesisBox({
  siteId,
  widgetId,
  title,
  locale,
  spec,
  component,
  binding,
  prefillPrompt,
  onOpenLegal,
}: RagSynthesisBoxProps) {
  const [prompt, setPrompt] = useState<string>("");
  const [submittedPrompt, setSubmittedPrompt] = useState<string>("");
  const [result, setResult] = useState<VisitorAIActionResponse | null>(null);
  const [editedLatex, setEditedLatex] = useState<string>("");
  const [pdfPreviewUrl, setPdfPreviewUrl] = useState<string | null>(null);
  const [compilingPdf, setCompilingPdf] = useState<boolean>(false);
  const [copied, setCopied] = useState<boolean>(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState<boolean>(false);
  const [streamingText, setStreamingText] = useState<string>("");
  const [streamPhase, setStreamPhase] = useState<string | null>(null);
  const abortControllerRef = useRef<AbortController | null>(null);

  const supportsLatexMode = Boolean(
    component?.rag_mode === "latex_document" ||
      binding?.rag_mode === "latex_document" ||
      component?.latex_pdf_mode ||
      binding?.latex_pdf_mode,
  );
  const [selectedMode, setSelectedMode] = useState<
    "markdown_assistant" | "latex_document"
  >(supportsLatexMode ? "markdown_assistant" : "markdown_assistant");

  useEffect(() => {
    if (prefillPrompt && prefillPrompt.trim()) {
      setPrompt(prefillPrompt);
      setSelectedMode("markdown_assistant");
    }
  }, [prefillPrompt]);

  useEffect(() => {
    return () => {
      abortControllerRef.current?.abort();
    };
  }, []);

  useEffect(() => {
    if (typeof window === "undefined") return;
    const onFillPrompt = (ev: Event) => {
      const detail = (ev as CustomEvent<{ text?: unknown }>).detail;
      if (detail && typeof detail.text === "string" && detail.text.trim()) {
        setPrompt(detail.text);
      }
    };
    window.addEventListener("awb:fill-rag-prompt", onFillPrompt);
    return () => window.removeEventListener("awb:fill-rag-prompt", onFillPrompt);
  }, []);

  const isLatexMode = Boolean(
    (supportsLatexMode && selectedMode === "latex_document") ||
      result?.rag_mode === "latex_document",
  );

  const webCfg = binding?.web_context_config;
  const webEnrichmentEnabled = Boolean(
    webCfg?.enable_url_fetch || webCfg?.enable_web_search,
  );

  const rawSuggested = component?.props?.suggested_prompts;
  const suggestedPrompts: string[] = Array.isArray(rawSuggested)
    ? rawSuggested.map((p) => String(p)).filter((p) => p.trim().length > 0)
    : [];

  useEffect(() => {
    return () => {
      if (pdfPreviewUrl) {
        URL.revokeObjectURL(pdfPreviewUrl);
      }
    };
  }, [pdfPreviewUrl]);

  const handleStop = () => {
    abortControllerRef.current?.abort();
  };

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault();
    if (!prompt.trim()) return;
    abortControllerRef.current?.abort();
    const controller = new AbortController();
    abortControllerRef.current = controller;

    setSubmitting(true);
    setErrorMsg(null);
    setResult(null);
    setEditedLatex("");
    setStreamingText("");
    setStreamPhase(null);
    setCopied(false);
    setSubmittedPrompt(prompt.trim());
    try {
      const client = new DataPlaneClient({ baseUrl: "", allowFallback: false });
      const res = await client.streamVisitorAIAction(
        siteId,
        {
          widget_id: widgetId,
          locale,
          input_text: prompt,
          ...(supportsLatexMode ? { requested_rag_mode: selectedMode } : {}),
        },
        {
          onStatus: (phase, reset) => {
            if (controller.signal.aborted) return;
            if (reset) {
              setStreamingText("");
            }
            setStreamPhase(phase);
          },
          onDelta: (delta) => {
            if (controller.signal.aborted) return;
            setStreamingText((prev) => prev + delta);
          },
        },
        controller.signal,
      );
      setResult(res);
      setStreamingText("");
      setStreamPhase(null);
      if (pdfPreviewUrl) {
        URL.revokeObjectURL(pdfPreviewUrl);
        setPdfPreviewUrl(null);
      }
      const candidateLatex = extractCleanLatex(
        res.latex_source ?? res.generated_text,
      );
      if (looksLikeLatexDocument(candidateLatex)) {
        setEditedLatex(candidateLatex);
      } else {
        setEditedLatex("");
      }
    } catch (err) {
      const isAbort =
        controller.signal.aborted ||
        (err instanceof Error && err.name === "AbortError");
      if (!isAbort) {
        setErrorMsg(formatAIActionError(err, spec, locale));
      }
    } finally {
      if (abortControllerRef.current === controller) {
        abortControllerRef.current = null;
      }
      setSubmitting(false);
      setStreamPhase(null);
    }
  };

  const handleCopyMarkdown = async () => {
    if (!result?.generated_text || typeof navigator === "undefined") return;
    try {
      await navigator.clipboard.writeText(result.generated_text);
      setCopied(true);
    } catch {
      setCopied(false);
    }
  };

  const handleDownloadTex = () => {
    const tex = editedLatex || result?.latex_source || result?.generated_text;
    if (!tex) return;
    const blob = new Blob([tex], { type: "application/x-tex;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = `${siteId}-document.tex`;
    document.body.appendChild(link);
    link.click();
    link.remove();
    URL.revokeObjectURL(url);
    sendVisitorEvent(siteId, {
      event_type: "download",
      path: typeof window !== "undefined" ? window.location.pathname : "/",
      asset_id: `${siteId}-document.tex`,
      asset_kind: "tex_source",
      widget_id: widgetId,
      locale,
    });
  };

  const handleCompilePdf = async () => {
    const tex = editedLatex || result?.latex_source || result?.generated_text;
    if (!tex) return;
    const safety = validateClientLatexSafety(tex);
    if (!safety.safe) {
      setErrorMsg(safety.errors.join(" "));
      return;
    }
    setCompilingPdf(true);
    setErrorMsg(null);
    try {
      const compiled = await compileLatexToPdf(tex);
      const buffer = new ArrayBuffer(compiled.pdfBytes.byteLength);
      new Uint8Array(buffer).set(compiled.pdfBytes);
      const pdfBlob = new Blob([buffer], { type: "application/pdf" });
      if (pdfPreviewUrl) {
        URL.revokeObjectURL(pdfPreviewUrl);
      }
      const nextUrl = URL.createObjectURL(pdfBlob);
      setPdfPreviewUrl(nextUrl);

      const link = document.createElement("a");
      link.href = nextUrl;
      link.download = `${siteId}-document.pdf`;
      document.body.appendChild(link);
      link.click();
      link.remove();
      sendVisitorEvent(siteId, {
        event_type: "download",
        path: typeof window !== "undefined" ? window.location.pathname : "/",
        asset_id: `${siteId}-document.pdf`,
        asset_kind: "pdf_cv",
        widget_id: widgetId,
        locale,
      });
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : "PDF compilation failed");
    } finally {
      setCompilingPdf(false);
    }
  };

  const placeholderText = isLatexMode
    ? t(spec, locale, "latex_placeholder")
    : webEnrichmentEnabled
      ? t(spec, locale, "smart_input_placeholder")
      : t(spec, locale, "rag_placeholder");
  const submitCtaLabel = isLatexMode
    ? t(spec, locale, "latex_submit_cta")
    : t(spec, locale, "rag_submit_cta");

  const latexSafety = editedLatex
    ? validateClientLatexSafety(editedLatex)
    : null;
  const lineCount = editedLatex ? editedLatex.split(/\r?\n/).length : 0;
  const activePhaseLabel = (() => {
    switch (streamPhase) {
      case "retrieving":
        return t(spec, locale, "streaming_phase_retrieving");
      case "thinking":
        return t(spec, locale, "streaming_phase_thinking");
      case "generating":
        return t(spec, locale, "streaming_phase_generating");
      case "repairing":
        return t(spec, locale, "streaming_phase_repairing");
      default:
        return t(spec, locale, "thinking_label");
    }
  })();
  const displayedMarkdown = result?.generated_text || streamingText;
  const markdownBlocks =
    displayedMarkdown && (!isLatexMode || !editedLatex)
      ? parseMarkdownBlocks(displayedMarkdown)
      : [];

  return (
    <div className="awb-window">
      <div className="awb-window-bar">
        <div className="flex items-center gap-3">
          <div className="awb-window-dots" aria-hidden="true">
            <span />
            <span />
            <span />
          </div>
          {title && (
            <h3 className="font-heading text-sm font-bold text-awb-text">
              {title}
            </h3>
          )}
        </div>
        {webEnrichmentEnabled && (
          <span className="awb-badge-accent px-2.5 py-0.5 text-[11px] font-medium">
            {t(spec, locale, "web_enrichment_active")}
          </span>
        )}
      </div>

      <div className="space-y-4 p-5 sm:p-6">
        {suggestedPrompts.length > 0 && (
          <div className="flex flex-wrap items-center gap-2">
            <span className="text-[11px] font-bold uppercase tracking-wider text-awb-muted">
              {t(spec, locale, "suggested_prompts_label")}:
            </span>
            {suggestedPrompts.slice(0, 4).map((sp) => (
              <button
                key={sp}
                type="button"
                onClick={() => setPrompt(sp)}
                className="rounded-full border border-awb-border bg-awb-surface px-3 py-1 text-xs font-medium text-awb-text transition hover:border-awb-primary"
              >
                {sp}
              </button>
            ))}
          </div>
        )}

        <form onSubmit={(e) => void handleSubmit(e)} className="space-y-3">
          {supportsLatexMode && (
            <div
              role="group"
              aria-label={t(spec, locale, "rag_mode_selector_label")}
              className="inline-flex flex-wrap items-center gap-1.5 border border-awb-border bg-awb-surface/70 p-1"
              style={{ borderRadius: "var(--awb-radius)" }}
            >
              <button
                type="button"
                aria-pressed={selectedMode === "markdown_assistant"}
                disabled={submitting}
                onClick={() => {
                  setSelectedMode("markdown_assistant");
                  setErrorMsg(null);
                }}
                className="px-3 py-1.5 text-xs font-semibold transition"
                style={{
                  borderRadius: "calc(var(--awb-radius) * 0.75)",
                  backgroundColor:
                    selectedMode === "markdown_assistant"
                      ? "var(--awb-active-bg)"
                      : "transparent",
                  color:
                    selectedMode === "markdown_assistant"
                      ? "var(--awb-active-text)"
                      : "var(--awb-text)",
                }}
              >
                {t(spec, locale, "rag_mode_ask_tab")}
              </button>
              <button
                type="button"
                aria-pressed={selectedMode === "latex_document"}
                disabled={submitting}
                onClick={() => {
                  setSelectedMode("latex_document");
                  setErrorMsg(null);
                }}
                className="px-3 py-1.5 text-xs font-semibold transition"
                style={{
                  borderRadius: "calc(var(--awb-radius) * 0.75)",
                  backgroundColor:
                    selectedMode === "latex_document"
                      ? "var(--awb-active-bg)"
                      : "transparent",
                  color:
                    selectedMode === "latex_document"
                      ? "var(--awb-active-text)"
                      : "var(--awb-text)",
                }}
              >
                {t(spec, locale, "rag_mode_pdf_tab")}
              </button>
            </div>
          )}

          <textarea
            rows={4}
            value={prompt}
            onChange={(e) => setPrompt(e.target.value)}
            placeholder={placeholderText}
            aria-label={title || submitCtaLabel}
            className="w-full border border-awb-border bg-awb-surface p-3.5 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
            style={{ borderRadius: "var(--awb-radius)" }}
          />

          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex flex-wrap items-center gap-2">
              <button
                type="submit"
                disabled={submitting}
                className="awb-btn-primary inline-flex items-center gap-2 px-5 py-2 text-sm font-semibold disabled:opacity-60"
              >
                {submitting && <SpinnerIcon className="h-4 w-4" />}
                <span>
                  {submitting ? activePhaseLabel : submitCtaLabel}
                </span>
              </button>

              {submitting && (
                <button
                  type="button"
                  onClick={handleStop}
                  className="border border-awb-border px-3 py-2 text-xs font-semibold text-awb-text hover:opacity-80"
                  style={{ borderRadius: "var(--awb-radius)" }}
                >
                  {t(spec, locale, "cancel_stream_cta")}
                </button>
              )}
            </div>

            {!isLatexMode && result?.generated_text && (
              <button
                type="button"
                onClick={() => void handleCopyMarkdown()}
                className="border border-awb-border px-3 py-1.5 text-xs font-medium text-awb-text hover:opacity-80"
                style={{ borderRadius: "var(--awb-radius)" }}
              >
                {copied
                  ? t(spec, locale, "copied_markdown")
                  : t(spec, locale, "copy_markdown")}
              </button>
            )}
          </div>
          <EuAiActNotice spec={spec} locale={locale} onOpenLegal={onOpenLegal} />
        </form>

        {errorMsg && (
          <p role="alert" className="text-sm text-rose-500">
            {errorMsg}
          </p>
        )}

        {submittedPrompt && (submitting || result || errorMsg) && (
          <div className="flex justify-end">
            <div
              className="max-w-xl rounded-full px-4 py-2 text-xs font-semibold"
              style={{
                backgroundColor: "var(--awb-active-bg)",
                color: "var(--awb-active-text)",
              }}
            >
              {submittedPrompt}
            </div>
          </div>
        )}

        {submitting && (isLatexMode || !streamingText) && (
          <div
            role="status"
            aria-live="polite"
            className="flex items-center gap-3 border border-awb-border bg-awb-surface/70 p-4"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            <SpinnerIcon className="h-5 w-5 shrink-0 text-awb-primary" />
            <div className="space-y-0.5">
              <p className="text-sm font-semibold text-awb-text">
                {activePhaseLabel}
              </p>
              <p className="text-xs text-awb-muted">
                {t(spec, locale, "thinking_sublabel")}
              </p>
            </div>
          </div>
        )}

        {(!isLatexMode || !editedLatex) && markdownBlocks.length > 0 && displayedMarkdown && (
          <div
            aria-live="polite"
            className="space-y-3 border border-awb-border bg-awb-surface/70 p-4"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            {submitting && (
              <div className="flex items-center gap-2 text-xs font-medium text-awb-muted">
                <SpinnerIcon className="h-3.5 w-3.5 text-awb-primary" />
                <span>{activePhaseLabel}</span>
              </div>
            )}
            <MarkdownBlocksView markdown={displayedMarkdown} />
          </div>
        )}

        {result?.retrieved_sources && result.retrieved_sources.length > 0 && (
          <details
            className="border border-awb-border bg-awb-surface/60 p-3.5"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            <summary className="cursor-pointer text-xs font-semibold text-awb-text">
              {t(spec, locale, "sources_accordion_label")} ({result.retrieved_sources.length})
            </summary>
            <RetrievedWebSourcesList
              sources={result.retrieved_sources}
              className="mt-2.5 space-y-1.5 text-xs"
            />
          </details>
        )}

        {isLatexMode && Boolean(editedLatex) && (
          <div
            aria-live="polite"
            className="space-y-3 border border-awb-border bg-awb-surface/70 p-4"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            <div className="flex flex-wrap items-center justify-between gap-2">
              <label
                htmlFor={`${widgetId}-tex-editor`}
                className="text-xs font-semibold text-awb-text"
              >
                {t(spec, locale, "latex_editor_label")} · {lineCount} lines
              </label>

              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={handleDownloadTex}
                  className="border border-awb-border px-3 py-1.5 text-xs font-semibold text-awb-text hover:opacity-80"
                  style={{ borderRadius: "var(--awb-radius)" }}
                >
                  {t(spec, locale, "download_tex_cta")}
                </button>
                <button
                  type="button"
                  disabled={
                    compilingPdf || Boolean(latexSafety && !latexSafety.safe)
                  }
                  onClick={() => void handleCompilePdf()}
                  className="awb-btn-primary px-3 py-1.5 text-xs font-semibold disabled:opacity-60"
                >
                  {compilingPdf
                    ? t(spec, locale, "compiling_pdf")
                    : t(spec, locale, "compile_pdf_cta")}
                </button>
              </div>
            </div>

            <div className={pdfPreviewUrl ? "grid gap-4 lg:grid-cols-2" : ""}>
              <textarea
                id={`${widgetId}-tex-editor`}
                rows={14}
                value={editedLatex}
                onChange={(e) => setEditedLatex(e.target.value)}
                spellCheck={false}
                className="w-full border border-awb-border bg-black/20 p-3 font-mono text-xs leading-relaxed text-awb-text focus:outline-none focus:ring-2 focus:ring-awb-primary"
                style={{ borderRadius: "var(--awb-radius)" }}
              />

              {latexSafety && !latexSafety.safe && (
                <p role="alert" className="text-xs text-rose-500">
                  {latexSafety.errors.join(" ")}
                </p>
              )}

              {pdfPreviewUrl && (
                <div className="space-y-2">
                  <p className="text-xs font-semibold text-awb-accent">
                    {t(spec, locale, "pdf_ready_label")}
                  </p>
                  <iframe
                    title={`${siteId} PDF Preview`}
                    src={pdfPreviewUrl}
                    className="h-96 w-full border border-awb-border bg-white"
                    style={{ borderRadius: "var(--awb-radius)" }}
                  />
                </div>
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
