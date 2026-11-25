import { type FormEvent, type ReactNode, useEffect, useState } from "react";
import type {
  ComponentSpec,
  InferenceBinding,
  LocaleCode,
  SiteSpec,
  VisitorAIActionResponse,
} from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import { t } from "../../lib/i18n.ts";
import {
  compileLatexToPdf,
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
}

function renderInlineNodes(text: string, keyPrefix: string): ReactNode[] {
  return parseInlineMarkdown(text).map((tok, idx) => {
    const key = `${keyPrefix}-${idx}`;
    if (tok.kind === "bold") {
      return <strong key={key}>{tok.text}</strong>;
    }
    if (tok.kind === "italic") {
      return <em key={key}>{tok.text}</em>;
    }
    if (tok.kind === "code") {
      return (
        <code
          key={key}
          className="rounded bg-slate-800/40 px-1.5 py-0.5 text-xs"
        >
          {tok.text}
        </code>
      );
    }
    if (tok.kind === "link") {
      return (
        <a
          key={key}
          href={tok.href}
          target="_blank"
          rel="noopener noreferrer"
          className="font-medium text-refero-accent underline underline-offset-4"
        >
          {tok.label}
        </a>
      );
    }
    return tok.text;
  });
}

function renderMarkdownBlock(block: MarkdownBlock, index: number): ReactNode {
  const key = `md-${index}`;
  if (block.kind === "hr") {
    return <hr key={key} className="my-3 border-refero-border" />;
  }
  if (block.kind === "heading") {
    const sizeClass =
      block.level === 1
        ? "text-xl"
        : block.level === 2
          ? "text-lg"
          : block.level === 3
            ? "text-base"
            : "text-sm";
    const Tag = `h${block.level}` as "h1" | "h2" | "h3" | "h4";
    return (
      <Tag key={key} className={`mt-3 ${sizeClass} font-bold text-refero-text`}>
        {renderInlineNodes(block.text, key)}
      </Tag>
    );
  }
  if (block.kind === "code") {
    return (
      <pre
        key={key}
        className="overflow-x-auto border border-refero-border bg-black/30 p-3 text-xs text-refero-text"
        style={{ borderRadius: "var(--refero-radius)" }}
      >
        <code>{block.code}</code>
      </pre>
    );
  }
  if (block.kind === "blockquote") {
    return (
      <blockquote
        key={key}
        className="border-l-2 border-refero-accent pl-3 text-sm italic text-refero-muted"
      >
        {renderInlineNodes(block.text, key)}
      </blockquote>
    );
  }
  if (block.kind === "list") {
    const ListTag = block.ordered ? "ol" : "ul";
    const listClass = block.ordered
      ? "list-decimal space-y-1 pl-5 text-sm"
      : "list-disc space-y-1 pl-5 text-sm";
    return (
      <ListTag key={key} className={listClass}>
        {block.items.map((item, idx) => (
          <li key={`${key}-li-${idx}`}>
            {renderInlineNodes(item, `${key}-li-${idx}`)}
          </li>
        ))}
      </ListTag>
    );
  }
  if (block.kind === "table") {
    return (
      <div key={key} className="overflow-x-auto">
        <table className="w-full border-collapse text-left text-xs">
          <thead>
            <tr className="border-b border-refero-border">
              {block.headers.map((header, idx) => (
                <th key={`${key}-th-${idx}`} className="px-2.5 py-1.5 font-semibold">
                  {renderInlineNodes(header, `${key}-th-${idx}`)}
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {block.rows.map((row, rIdx) => (
              <tr key={`${key}-tr-${rIdx}`} className="border-b border-refero-border/50">
                {row.map((cell, cIdx) => (
                  <td key={`${key}-td-${rIdx}-${cIdx}`} className="px-2.5 py-1.5">
                    {renderInlineNodes(cell, `${key}-td-${rIdx}-${cIdx}`)}
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    );
  }
  return (
    <p key={key} className="text-sm leading-relaxed text-refero-text">
      {renderInlineNodes(block.text, key)}
    </p>
  );
}

function triggerFileDownload(
  bytes: Uint8Array | string,
  filename: string,
  mimeType: string,
): void {
  if (typeof document === "undefined") return;
  const blobPart: BlobPart =
    typeof bytes === "string" ? bytes : new Uint8Array(bytes);
  const blob = new Blob([blobPart], { type: mimeType });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}

export function RagSynthesisBox({
  siteId,
  widgetId,
  title,
  locale,
  spec,
  component,
  binding,
}: RagSynthesisBoxProps) {
  const [prompt, setPrompt] = useState<string>("");
  const [result, setResult] = useState<VisitorAIActionResponse | null>(null);
  const [editedLatex, setEditedLatex] = useState<string>("");
  const [pdfPreviewUrl, setPdfPreviewUrl] = useState<string | null>(null);
  const [compilingPdf, setCompilingPdf] = useState<boolean>(false);
  const [copied, setCopied] = useState<boolean>(false);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState<boolean>(false);

  const isLatexMode = Boolean(
    component?.latex_pdf_mode ||
      component?.rag_mode === "latex_document" ||
      binding?.latex_pdf_mode ||
      binding?.rag_mode === "latex_document" ||
      result?.rag_mode === "latex_document" ||
      result?.latex_source,
  );

  useEffect(() => {
    return () => {
      if (pdfPreviewUrl) {
        URL.revokeObjectURL(pdfPreviewUrl);
      }
    };
  }, [pdfPreviewUrl]);

  const placeholderText =
    (typeof component?.props?.[`placeholder_${locale}`] === "string"
      ? String(component.props[`placeholder_${locale}`])
      : "") ||
    t(spec, locale, isLatexMode ? "latex_placeholder" : "rag_placeholder");

  const submitCtaLabel =
    (typeof component?.props?.[`submit_label_${locale}`] === "string"
      ? String(component.props[`submit_label_${locale}`])
      : "") ||
    t(spec, locale, isLatexMode ? "latex_submit_cta" : "rag_submit_cta");

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault();
    if (!prompt.trim()) return;
    setSubmitting(true);
    setErrorMsg(null);
    setCopied(false);
    try {
      const client = new DataPlaneClient({ baseUrl: "", allowFallback: false });
      const res = await client.runVisitorAIAction(siteId, {
        widget_id: widgetId,
        locale,
        input_text: prompt,
      });
      setResult(res);
      const texBody = res.latex_source ?? res.generated_text ?? "";
      if (
        res.rag_mode === "latex_document" ||
        res.latex_source ||
        isLatexMode
      ) {
        setEditedLatex(texBody);
        if (pdfPreviewUrl) {
          URL.revokeObjectURL(pdfPreviewUrl);
          setPdfPreviewUrl(null);
        }
      }
    } catch (err) {
      setErrorMsg(
        err instanceof Error ? err.message : "Could not generate response.",
      );
    } finally {
      setSubmitting(false);
    }
  };

  const handleCopyMarkdown = async () => {
    const text = result?.generated_text;
    if (!text || typeof navigator === "undefined" || !navigator.clipboard) {
      return;
    }
    try {
      await navigator.clipboard.writeText(text);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1800);
    } catch {
      // Ignore clipboard permission errors
    }
  };

  const handleDownloadTex = () => {
    if (!editedLatex.trim()) return;
    triggerFileDownload(
      editedLatex,
      `${siteId}-document.tex`,
      "application/x-tex;charset=utf-8",
    );
  };

  const handleCompilePdf = async () => {
    if (!editedLatex.trim()) return;
    setCompilingPdf(true);
    setErrorMsg(null);
    try {
      const compiled = await compileLatexToPdf(editedLatex);
      if (pdfPreviewUrl) {
        URL.revokeObjectURL(pdfPreviewUrl);
      }
      const previewBlob = new Blob([new Uint8Array(compiled.pdfBytes)], {
        type: "application/pdf",
      });
      setPdfPreviewUrl(URL.createObjectURL(previewBlob));
      triggerFileDownload(
        compiled.pdfBytes,
        `${siteId}-document.pdf`,
        "application/pdf",
      );
    } catch (err) {
      setErrorMsg(
        err instanceof Error ? err.message : "PDF compilation failed.",
      );
    } finally {
      setCompilingPdf(false);
    }
  };

  const latexSafety = isLatexMode && editedLatex
    ? validateClientLatexSafety(editedLatex)
    : null;
  const lineCount = editedLatex ? editedLatex.split("\n").length : 0;
  const markdownBlocks =
    !isLatexMode && result?.generated_text
      ? parseMarkdownBlocks(result.generated_text)
      : [];

  return (
    <div className="refero-surface-card space-y-4 p-6">
      {title && <h3 className="text-lg font-semibold">{title}</h3>}

      <form onSubmit={(e) => void handleSubmit(e)} className="space-y-3">
        <textarea
          rows={4}
          value={prompt}
          onChange={(e) => setPrompt(e.target.value)}
          placeholder={placeholderText}
          aria-label={title || submitCtaLabel}
          className="w-full border border-refero-border bg-refero-bg p-3 text-sm text-refero-text placeholder:text-refero-muted focus:outline-none focus:ring-2 focus:ring-refero-primary"
          style={{ borderRadius: "var(--refero-radius)" }}
        />

        <div className="flex flex-wrap items-center justify-between gap-3">
          <button
            type="submit"
            disabled={submitting}
            className="refero-btn-primary px-4 py-2 text-sm font-semibold disabled:opacity-60"
          >
            {submitting ? t(spec, locale, "generating") : submitCtaLabel}
          </button>

          {!isLatexMode && result?.generated_text && (
            <button
              type="button"
              onClick={() => void handleCopyMarkdown()}
              className="border border-refero-border px-3 py-1.5 text-xs font-medium text-refero-text hover:opacity-80"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              {copied
                ? t(spec, locale, "copied_markdown")
                : t(spec, locale, "copy_markdown")}
            </button>
          )}
        </div>
      </form>

      {errorMsg && (
        <p role="alert" className="text-sm text-rose-400">
          {errorMsg}
        </p>
      )}

      {!isLatexMode && markdownBlocks.length > 0 && (
        <div
          aria-live="polite"
          className="awb-markdown space-y-2.5 border border-refero-border bg-refero-bg/70 p-4"
          style={{ borderRadius: "var(--refero-radius)" }}
        >
          {markdownBlocks.map((block, idx) => renderMarkdownBlock(block, idx))}
        </div>
      )}

      {isLatexMode && (result?.generated_text || editedLatex) && (
        <div
          aria-live="polite"
          className="space-y-3 border border-refero-border bg-refero-bg/70 p-4"
          style={{ borderRadius: "var(--refero-radius)" }}
        >
          <div className="flex flex-wrap items-center justify-between gap-2">
            <label
              htmlFor={`${widgetId}-tex-editor`}
              className="text-xs font-semibold text-refero-text"
            >
              {t(spec, locale, "latex_editor_label")} · {lineCount} lines
            </label>

            <div className="flex flex-wrap items-center gap-2">
              <button
                type="button"
                onClick={handleDownloadTex}
                className="border border-refero-border px-3 py-1.5 text-xs font-semibold text-refero-text hover:opacity-80"
                style={{ borderRadius: "var(--refero-radius)" }}
              >
                {t(spec, locale, "download_tex_cta")}
              </button>
              <button
                type="button"
                disabled={compilingPdf || Boolean(latexSafety && !latexSafety.safe)}
                onClick={() => void handleCompilePdf()}
                className="refero-btn-primary px-3 py-1.5 text-xs font-semibold disabled:opacity-60"
              >
                {compilingPdf
                  ? t(spec, locale, "compiling_pdf")
                  : t(spec, locale, "compile_pdf_cta")}
              </button>
            </div>
          </div>

          <textarea
            id={`${widgetId}-tex-editor`}
            rows={14}
            value={editedLatex}
            onChange={(e) => setEditedLatex(e.target.value)}
            spellCheck={false}
            className="w-full border border-refero-border bg-black/30 p-3 font-mono text-xs leading-relaxed text-refero-text focus:outline-none focus:ring-2 focus:ring-refero-primary"
            style={{ borderRadius: "var(--refero-radius)" }}
          />

          {latexSafety && !latexSafety.safe && (
            <p role="alert" className="text-xs text-rose-400">
              {latexSafety.errors.join(" ")}
            </p>
          )}

          {pdfPreviewUrl && (
            <div className="space-y-2 pt-2">
              <p className="text-xs font-semibold text-refero-accent">
                {t(spec, locale, "pdf_ready_label")}
              </p>
              <iframe
                title={`${siteId} PDF Preview`}
                src={pdfPreviewUrl}
                className="h-96 w-full border border-refero-border bg-white"
                style={{ borderRadius: "var(--refero-radius)" }}
              />
            </div>
          )}
        </div>
      )}
    </div>
  );
}
