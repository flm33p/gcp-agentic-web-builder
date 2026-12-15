import type { ReactNode } from "react";
import {
  type MarkdownBlock,
  parseInlineMarkdown,
  parseMarkdownBlocks,
} from "../../lib/markdown.ts";

export interface MarkdownBlocksViewProps {
  markdown: string;
  preserveLineBreaks?: boolean;
  className?: string;
}

export function renderInlineMarkdownNodes(text: string): ReactNode[] {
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

export function renderMarkdownBlock(
  block: MarkdownBlock,
  key: number,
  preserveLineBreaks = false,
): ReactNode {
  if (block.kind === "heading") {
    if (block.level === 1) {
      return (
        <h3 key={key} className="text-lg font-bold">
          {renderInlineMarkdownNodes(block.text)}
        </h3>
      );
    }
    if (block.level === 2) {
      return (
        <h4 key={key} className="text-base font-bold">
          {renderInlineMarkdownNodes(block.text)}
        </h4>
      );
    }
    return (
      <h5 key={key} className="text-sm font-bold">
        {renderInlineMarkdownNodes(block.text)}
      </h5>
    );
  }
  if (block.kind === "list") {
    const ListTag = block.ordered ? "ol" : "ul";
    const olStart =
      block.ordered && block.start && block.start > 1
        ? block.start
        : undefined;
    return (
      <ListTag
        key={key}
        start={olStart}
        className={`space-y-1 pl-5 text-sm ${block.ordered ? "list-decimal" : "list-disc"}`}
      >
        {block.items.map((item, idx) => (
          <li key={idx}>{renderInlineMarkdownNodes(item)}</li>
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
        {renderInlineMarkdownNodes(block.text)}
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
                  {renderInlineMarkdownNodes(header)}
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
                    {renderInlineMarkdownNodes(cell)}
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
    <p
      key={key}
      className={`text-sm leading-relaxed ${preserveLineBreaks ? "whitespace-pre-line" : ""}`}
    >
      {renderInlineMarkdownNodes(block.text)}
    </p>
  );
}

export function MarkdownBlocksView({
  markdown,
  preserveLineBreaks = false,
  className = "awb-markdown space-y-2.5",
}: MarkdownBlocksViewProps) {
  const blocks = parseMarkdownBlocks(markdown, { preserveLineBreaks });
  if (blocks.length === 0) return null;
  return (
    <div className={className}>
      {blocks.map((block, idx) =>
        renderMarkdownBlock(block, idx, preserveLineBreaks),
      )}
    </div>
  );
}
