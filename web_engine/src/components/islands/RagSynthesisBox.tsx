import { type FormEvent, type ReactNode, useEffect, useState } from "react";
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
  looksLikeLatexDocument,
  validateClientLatexSafety,
} from "../../lib/latex-wasm.ts";
import {
  type MarkdownBlock,
  parseInlineMarkdown,
  parseMarkdownBlocks,
} from "../../lib/markdown.ts";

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

function renderInlineNodes(text: string): ReactNode[] {
  return parseInlineMarkdown(text).map((tok, idx) => {
    if (tok.kind === "bold") {
      return <strong key={idx}>{tok.text}</strong>;
    }
    if (tok.kind === "italic") {
      return <em key={idx}>{tok.text}</em>;
    }
    if (tok.kind === "code") {
      return <code key={idx}>{tok.text}</code>;
    }
    if (tok.kind === "link") {
      return (
        <a
          key={idx}
          href={tok.href}
          target="_blank"
          rel="noopener noreferrer"
          className="text-awb-accent underline underline-offset-4"
        >
          {tok.label}
        </a>
      );
    }
    return <span key={idx}>{tok.text}</span>;
  });
}

function renderMarkdownBlock(block: MarkdownBlock, key: number): ReactNode {
  if (block.kind === "heading") {
    if (block.level === 1) {
      return (
        <h3 key={key} className="text-lg font-bold">
          {renderInlineNodes(block.text)}
        </h3>
      );
    }
    if (block.level === 2) {
      return (
        <h4 key={key} className="text-base font-bold">
          {renderInlineNodes(block.text)}
        </h4>
      );
    }
    return (
      <h5 key={key} className="text-sm font-bold">
        {renderInlineNodes(block.text)}
      </h5>
    );
  }
  if (block.kind === "list") {
    const ListTag = block.ordered ? "ol" : "ul";
    return (
      <ListTag
        key={key}
        className={`space-y-1 pl-5 text-sm ${block.ordered ? "list-decimal" : "list-disc"}`}
      >
        {block.items.map((item, idx) => (
          <li key={idx}>{renderInlineNodes(item)}</li>
        ))}
      </ListTag>
    );
  }
  if (block.kind === "blockquote") {
    return (
      <blockquote
        key={key}
        className="border-l-2 border-awb-accent pl-3 text-sm italic text-awb-muted"
      >
        {renderInlineNodes(block.text)}
      </blockquote>
    );
  }
  if (block.kind === "code") {
    return (
      <pre
        key={key}
        className="overflow-x-auto border border-awb-border bg-black/25 p-3 font-mono text-xs text-awb-text"
        style={{ borderRadius: "var(--awb-radius)" }}
      >
        <code>{block.code}</code>
      </pre>
    );
  }
  if (block.kind === "table") {
    return (
      <div key={key} className="overflow-x-auto">
        <table className="w-full border-collapse border border-awb-border text-xs">
          <thead>
            <tr className="bg-awb-surface">
              {block.headers.map((header, idx) => (
                <th
                  key={idx}
                  className="border border-awb-border px-2.5 py-1.5 text-left font-semibold"
                >
                  {renderInlineNodes(header)}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {block.rows.map((row, rIdx) => (
              <tr key={rIdx}>
                {row.map((cell, cIdx) => (
                  <td
                    key={cIdx}
                    className="border border-awb-border px-2.5 py-1.5"
                  >
                    {renderInlineNodes(cell)}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    );
  }
  if (block.kind === "hr") {
    return <hr key={key} className="border-awb-border" />;
  }
  return (
    <p key={key} className="text-sm leading-relaxed">
      {renderInlineNodes(block.text)}
    </p>
  );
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

  useEffect(() => {
    if (prefillPrompt && prefillPrompt.trim()) {
      setPrompt(prefillPrompt);
    }
  }, [prefillPrompt]);

  const isLatexMode = Boolean(
    component?.rag_mode === "latex_document" ||
      binding?.rag_mode === "latex_document" ||
      component?.latex_pdf_mode ||
      binding?.latex_pdf_mode ||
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

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault();
    if (!prompt.trim()) return;
    setSubmitting(true);
    setErrorMsg(null);
    setResult(null);
    setEditedLatex("");
    setCopied(false);
    setSubmittedPrompt(prompt.trim());
    try {
      const client = new DataPlaneClient({ baseUrl: "", allowFallback: false });
      const res = await client.runVisitorAIAction(siteId, {
        widget_id: widgetId,
        locale,
        input_text: prompt,
      });
      setResult(res);
      if (pdfPreviewUrl) {
        URL.revokeObjectURL(pdfPreviewUrl);
        setPdfPreviewUrl(null);
      }
      if (
        res.latex_source ||
        (res.rag_mode === "latex_document" &&
          looksLikeLatexDocument(res.generated_text))
      ) {
        setEditedLatex(res.latex_source ?? res.generated_text ?? "");
      } else {
        setEditedLatex("");
      }
    } catch (err) {
      setErrorMsg(formatAIActionError(err, spec, locale));
    } finally {
      setSubmitting(false);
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
  const markdownBlocks =
    result?.generated_text && (!isLatexMode || !editedLatex)
      ? parseMarkdownBlocks(result.generated_text)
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
            <button
              type="submit"
              disabled={submitting}
              className="awb-btn-primary inline-flex items-center gap-2 px-5 py-2 text-sm font-semibold disabled:opacity-60"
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
                {submitting ? t(spec, locale, "thinking_label") : submitCtaLabel}
              </span>
            </button>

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

        {submitting && (
          <div
            role="status"
            aria-live="polite"
            className="flex items-center gap-3 border border-awb-border bg-awb-surface/70 p-4"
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
                {t(spec, locale, "thinking_sublabel")}
              </p>
            </div>
          </div>
        )}

        {(!isLatexMode || !editedLatex) && markdownBlocks.length > 0 && (
          <div
            aria-live="polite"
            className="awb-markdown space-y-2.5 border border-awb-border bg-awb-surface/70 p-4"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            {markdownBlocks.map((block, idx) => renderMarkdownBlock(block, idx))}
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
            <ul className="mt-2.5 space-y-1.5 text-xs">
              {result.retrieved_sources
                .filter((src) => src.url.startsWith("https://"))
                .map((src) => (
                <li
                  key={`${src.mode}-${src.url}`}
                  className="flex items-center justify-between gap-2"
                >
                  <a
                    href={src.url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="truncate font-medium text-awb-accent underline underline-offset-4"
                  >
                    {src.title || src.url}
                  </a>
                  <span className="shrink-0 rounded-full border border-awb-border px-2 py-0.5 text-[10px] uppercase text-awb-muted">
                    {src.mode === "url_fetch" ? "URL" : "Search"}
                  </span>
                </li>
              ))}
            </ul>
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
