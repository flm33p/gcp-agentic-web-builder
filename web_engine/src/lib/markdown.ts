export type MarkdownInlineToken =
  | { kind: "text"; text: string }
  | { kind: "bold"; text: string }
  | { kind: "italic"; text: string }
  | { kind: "code"; text: string }
  | { kind: "link"; label: string; href: string };

export type MarkdownBlock =
  | { kind: "heading"; level: 1 | 2 | 3 | 4; text: string }
  | { kind: "paragraph"; text: string }
  | { kind: "list"; ordered: boolean; start?: number; items: string[] }
  | { kind: "blockquote"; text: string }
  | { kind: "code"; language: string; code: string }
  | { kind: "table"; headers: string[]; rows: string[][] }
  | { kind: "hr" };

export function isSafeMarkdownUrl(url: string): boolean {
  const trimmed = url.trim();
  if (!trimmed) return false;
  const lowered = trimmed.toLowerCase();
  return (
    lowered.startsWith("https://") ||
    lowered.startsWith("http://") ||
    lowered.startsWith("mailto:") ||
    trimmed.startsWith("/") ||
    trimmed.startsWith("#")
  );
}

export function parseInlineMarkdown(text: string): MarkdownInlineToken[] {
  const tokens: MarkdownInlineToken[] = [];
  const pattern =
    /(\*\*[^*\n]+\*\*|\*[^*\n]+\*|`[^`\n]+`|\[[^\]\n]+\]\([^)\n]+\))/g;
  let lastIdx = 0;
  let match: RegExpExecArray | null;

  while ((match = pattern.exec(text)) !== null) {
    if (match.index > lastIdx) {
      tokens.push({ kind: "text", text: text.slice(lastIdx, match.index) });
    }
    const raw = match[0];
    if (raw.startsWith("**") && raw.endsWith("**")) {
      tokens.push({ kind: "bold", text: raw.slice(2, -2) });
    } else if (raw.startsWith("*") && raw.endsWith("*")) {
      tokens.push({ kind: "italic", text: raw.slice(1, -1) });
    } else if (raw.startsWith("`") && raw.endsWith("`")) {
      tokens.push({ kind: "code", text: raw.slice(1, -1) });
    } else if (raw.startsWith("[")) {
      const linkMatch = /^\[([^\]\n]+)\]\(([^)\n]+)\)$/.exec(raw);
      if (linkMatch && isSafeMarkdownUrl(linkMatch[2])) {
        tokens.push({
          kind: "link",
          label: linkMatch[1],
          href: linkMatch[2].trim(),
        });
      } else {
        tokens.push({ kind: "text", text: linkMatch ? linkMatch[1] : raw });
      }
    }
    lastIdx = pattern.lastIndex;
  }

  if (lastIdx < text.length) {
    tokens.push({ kind: "text", text: text.slice(lastIdx) });
  }
  return tokens;
}

function splitTableCells(line: string): string[] {
  return line
    .trim()
    .replace(/^\|/, "")
    .replace(/\|$/, "")
    .split("|")
    .map((cell) => cell.trim());
}

function isTableSeparatorLine(line: string): boolean {
  const trimmed = line.trim();
  return /^\|?(\s*:?-{3,}:?\s*\|)+\s*:?-{3,}:?\s*\|?$/.test(trimmed) ||
    /^\|?\s*:?-{3,}:?\s*\|$/.test(trimmed);
}

const BOX_DRAWING_RE = /[┌┐└┘├┤┬┴┼─│▼▲►◄═║╔╗╚╝]/;
const ASCII_BOX_LINE_RE = /^\s*[+|][-+=]{2,}[+|]\s*$/;

function isDiagramLine(line: string): boolean {
  return BOX_DRAWING_RE.test(line) || ASCII_BOX_LINE_RE.test(line);
}

function isDiagramContinuationLine(line: string): boolean {
  return (
    isDiagramLine(line) ||
    /^\s{2,}\S/.test(line) ||
    /^\s*[+|│║]/.test(line)
  );
}

export function parseMarkdownBlocks(
  markdown: string,
  options?: { preserveLineBreaks?: boolean },
): MarkdownBlock[] {
  const preserveLineBreaks = options?.preserveLineBreaks ?? false;
  const lines = markdown.replace(/\r\n/g, "\n").split("\n");
  const blocks: MarkdownBlock[] = [];
  let i = 0;

  while (i < lines.length) {
    const line = lines[i];
    const trimmed = line.trim();

    if (!trimmed) {
      i++;
      continue;
    }

    if (trimmed.startsWith("```")) {
      const language = trimmed.slice(3).trim();
      const codeLines: string[] = [];
      i++;
      while (i < lines.length && !lines[i].trim().startsWith("```")) {
        codeLines.push(lines[i]);
        i++;
      }
      if (i < lines.length) i++;
      blocks.push({ kind: "code", language, code: codeLines.join("\n") });
      continue;
    }

    if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) {
      blocks.push({ kind: "hr" });
      i++;
      continue;
    }

    const headingMatch = /^(#{1,4})\s+(.+)$/.exec(trimmed);
    if (headingMatch) {
      const level = Math.min(4, headingMatch[1].length) as 1 | 2 | 3 | 4;
      blocks.push({ kind: "heading", level, text: headingMatch[2].trim() });
      i++;
      continue;
    }

    if (
      trimmed.includes("|") &&
      i + 1 < lines.length &&
      isTableSeparatorLine(lines[i + 1])
    ) {
      const headers = splitTableCells(trimmed);
      i += 2;
      const rows: string[][] = [];
      while (i < lines.length && lines[i].trim().includes("|")) {
        rows.push(splitTableCells(lines[i]));
        i++;
      }
      blocks.push({ kind: "table", headers, rows });
      continue;
    }

    if (isDiagramLine(line)) {
      const hasBoxChars = BOX_DRAWING_RE.test(line);
      const diagramLines: string[] = [line];
      let j = i + 1;
      while (
        j < lines.length &&
        lines[j].trim().length > 0 &&
        isDiagramContinuationLine(lines[j])
      ) {
        diagramLines.push(lines[j]);
        j++;
      }
      if (diagramLines.length >= 2 || hasBoxChars) {
        blocks.push({
          kind: "code",
          language: "text",
          code: diagramLines.join("\n"),
        });
        i = j;
        continue;
      }
    }

    if (trimmed.startsWith(">")) {
      const quoteLines: string[] = [];
      while (i < lines.length && lines[i].trim().startsWith(">")) {
        quoteLines.push(lines[i].trim().replace(/^>\s?/, ""));
        i++;
      }
      blocks.push({ kind: "blockquote", text: quoteLines.join(" ") });
      continue;
    }

    if (/^[-*]\s+/.test(trimmed)) {
      const items: string[] = [];
      while (i < lines.length && /^[-*]\s+/.test(lines[i].trim())) {
        items.push(lines[i].trim().replace(/^[-*]\s+/, ""));
        i++;
      }
      blocks.push({ kind: "list", ordered: false, items });
      continue;
    }

    if (/^\d+\.\s+/.test(trimmed)) {
      const startMatch = /^(\d+)\.\s+/.exec(trimmed);
      const start = startMatch ? Number.parseInt(startMatch[1], 10) : 1;
      const items: string[] = [];
      while (i < lines.length && /^\d+\.\s+/.test(lines[i].trim())) {
        items.push(lines[i].trim().replace(/^\d+\.\s+/, ""));
        i++;
      }
      blocks.push({ kind: "list", ordered: true, start, items });
      continue;
    }

    const paraLines: string[] = [];
    while (i < lines.length) {
      const rawLine = lines[i];
      const cur = rawLine.trim();
      if (
        !cur ||
        cur.startsWith("```") ||
        /^(#{1,4})\s+/.test(cur) ||
        cur.startsWith(">") ||
        /^[-*]\s+/.test(cur) ||
        /^\d+\.\s+/.test(cur) ||
        /^(-{3,}|\*{3,}|_{3,})$/.test(cur) ||
        isDiagramLine(rawLine)
      ) {
        break;
      }
      paraLines.push(cur);
      i++;
    }
    if (paraLines.length > 0) {
      blocks.push({
        kind: "paragraph",
        text: paraLines.join(preserveLineBreaks ? "\n" : " "),
      });
    }
  }

  return blocks;
}
