export interface LatexSafetyReport {
  safe: boolean;
  errors: string[];
}

export type InlineTextStyle = "regular" | "bold" | "italic" | "boldItalic" | "mono";

export type RgbColor = [number, number, number];

export interface StyledTextRun {
  text: string;
  style: InlineTextStyle;
  color?: RgbColor;
  fontSizeScale?: number;
  href?: string;
}

interface PdfLinkAnnotation {
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  uri: string;
}

export type CvLayoutStyle = "banking" | "classic" | "casual";

export interface CvHeaderMetadata {
  docClass: "moderncv" | "article";
  cvStyle: CvLayoutStyle;
  cvColor: string;
  marginX: number;
  marginY?: number;
  customColors?: Record<string, RgbColor>;
  uppercaseSections?: boolean;
  name: string;
  title?: string;
  address?: string;
  phones: string[];
  email?: string;
  homepage?: string;
  socials: Array<{ network: string; handle: string }>;
  extrainfo?: string;
  author?: string;
  date?: string;
}

export type LatexDocBlock =
  | { kind: "title"; title: string; author?: string; date?: string }
  | { kind: "cv_header"; metadata: CvHeaderMetadata }
  | { kind: "section"; level: 1 | 2; text: string }
  | { kind: "cv_item"; label: string; value: string; extra?: string }
  | {
      kind: "cv_entry";
      years: string;
      title: string;
      institution: string;
      city?: string;
      grade?: string;
      description?: string;
    }
  | {
      kind: "cv_double_item";
      leftLabel: string;
      leftValue: string;
      rightLabel: string;
      rightValue: string;
    }
  | { kind: "list_item"; text: string }
  | { kind: "paragraph"; text: string; centered?: boolean }
  | { kind: "rule" };

const FORBIDDEN_LATEX_PATTERNS: Array<{ id: string; pattern: RegExp }> = [
  { id: "write18", pattern: /\\write18\b/i },
  { id: "ShellEscape", pattern: /\\ShellEscape\b/i },
  { id: "openout", pattern: /\\openout\b/i },
  { id: "openin", pattern: /\\openin\b/i },
  { id: "newwrite", pattern: /\\newwrite\b/i },
  { id: "catcode", pattern: /\\catcode\b/i },
  { id: "directlua", pattern: /\\directlua\b/i },
  { id: "readline", pattern: /\\readline\b/i },
  { id: "system_input", pattern: /\\(?:input|include)\s*\{\s*\//i },
  { id: "parent_traversal", pattern: /\\(?:input|include)\s*\{[^}]*\.\.\//i },
];

export function extractCleanLatex(rawText: string | null | undefined): string {
  const cleaned = (rawText ?? "").trim();
  if (!cleaned) return "";

  let candidate = "";
  const taggedFence = /```(?:latex|tex)\s*\n([\s\S]*?)```/i.exec(cleaned);
  if (taggedFence) {
    candidate = taggedFence[1].trim();
  } else {
    const genericFenceRe = /```[^\n]*\n([\s\S]*?)```/g;
    let match: RegExpExecArray | null;
    while ((match = genericFenceRe.exec(cleaned)) !== null) {
      const body = match[1].trim();
      if (body.includes("\\documentclass") || body.includes("\\begin{document}")) {
        candidate = body;
        break;
      }
    }
  }

  if (!candidate) {
    const unclosedFence = /```(?:latex|tex)?\s*\n([\s\S]*)/i.exec(cleaned);
    if (unclosedFence) {
      const body = unclosedFence[1].trim();
      if (body.includes("\\documentclass") || body.includes("\\begin{document}")) {
        candidate = body;
      }
    }
  }

  if (!candidate) {
    candidate = cleaned;
  }

  const docIdx = candidate.indexOf("\\documentclass");
  const beginIdx = candidate.indexOf("\\begin{document}");
  const startIdx = docIdx !== -1 ? docIdx : beginIdx;
  if (startIdx !== -1) {
    const endIdx = candidate.lastIndexOf("\\end{document}");
    if (endIdx > startIdx) {
      candidate = candidate.slice(startIdx, endIdx + "\\end{document}".length).trim();
    } else {
      candidate = candidate.slice(startIdx).trim();
    }
  }

  if (!candidate.includes("\\end{document}")) {
    candidate = candidate.replace(/\n?```\s*$/, "").trim();
  }

  return candidate;
}

export function looksLikeLatexDocument(text: string | null | undefined): boolean {
  const trimmed = extractCleanLatex(text);
  if (!trimmed) return false;
  return (
    trimmed.includes("\\documentclass") ||
    (trimmed.includes("\\begin{document}") && trimmed.includes("\\end{document}"))
  );
}

export function validateClientLatexSafety(texSource: string): LatexSafetyReport {
  const trimmed = (texSource ?? "").trim();
  const errors: string[] = [];

  if (!trimmed.includes("\\documentclass")) {
    errors.push("Missing \\documentclass declaration.");
  }
  if (
    !trimmed.includes("\\begin{document}") ||
    !trimmed.includes("\\end{document}")
  ) {
    errors.push("Missing \\begin{document} ... \\end{document} envelope.");
  }
  for (const rule of FORBIDDEN_LATEX_PATTERNS) {
    if (rule.pattern.test(trimmed)) {
      errors.push(`Forbidden unsafe LaTeX primitive: ${rule.id}`);
    }
  }
  return { safe: errors.length === 0, errors };
}

function stripLatexComments(src: string): string {
  return src
    .replace(/\r\n/g, "\n")
    .split("\n")
    .map((line) => line.replace(/(?<!\\)%.*$/, ""))
    .join("\n");
}

function skipWs(src: string, pos: number): number {
  let i = pos;
  while (i < src.length && /\s/.test(src[i])) {
    i++;
  }
  return i;
}

function skipHorizWs(src: string, pos: number): number {
  let i = pos;
  while (i < src.length && (src[i] === " " || src[i] === "\t")) {
    i++;
  }
  return i;
}

function readBracedArg(
  src: string,
  pos: number,
  allowNewlines = true,
): { value: string; nextPos: number } | null {
  const start = allowNewlines ? skipWs(src, pos) : skipHorizWs(src, pos);
  if (start >= src.length || src[start] !== "{") {
    return null;
  }
  let depth = 0;
  let i = start;
  while (i < src.length) {
    const ch = src[i];
    if (ch === "\\") {
      i += 2;
      continue;
    }
    if (ch === "{") {
      depth++;
    } else if (ch === "}") {
      depth--;
      if (depth === 0) {
        return {
          value: src.slice(start + 1, i),
          nextPos: i + 1,
        };
      }
    }
    i++;
  }
  return null;
}

function readOptionalBracketArg(
  src: string,
  pos: number,
): { value: string; nextPos: number } | null {
  const start = skipWs(src, pos);
  if (start >= src.length || src[start] !== "[") {
    return null;
  }
  let depth = 0;
  let i = start;
  while (i < src.length) {
    const ch = src[i];
    if (ch === "\\") {
      i += 2;
      continue;
    }
    if (ch === "[") {
      depth++;
    } else if (ch === "]") {
      depth--;
      if (depth === 0) {
        return {
          value: src.slice(start + 1, i),
          nextPos: i + 1,
        };
      }
    }
    i++;
  }
  return null;
}

function findCommandArgs(
  src: string,
  commandName: string,
  requiredArgs: number,
  optionalArg = false,
): Array<{ opt?: string; args: string[]; start: number; end: number }> {
  const results: Array<{ opt?: string; args: string[]; start: number; end: number }> = [];
  const escaped = commandName.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const re = new RegExp(`\\\\${escaped}(?![a-zA-Z])`, "g");
  let match: RegExpExecArray | null;
  while ((match = re.exec(src)) !== null) {
    let cursor = match.index + match[0].length;
    let optVal: string | undefined;
    if (optionalArg) {
      const opt = readOptionalBracketArg(src, cursor);
      if (opt) {
        optVal = opt.value;
        cursor = opt.nextPos;
      }
    }
    const args: string[] = [];
    let ok = true;
    for (let k = 0; k < requiredArgs; k++) {
      const arg = readBracedArg(src, cursor);
      if (!arg) {
        ok = false;
        break;
      }
      args.push(arg.value);
      cursor = arg.nextPos;
    }
    if (ok) {
      results.push({ opt: optVal, args, start: match.index, end: cursor });
      re.lastIndex = cursor;
    }
  }
  return results;
}

function upgradeStyle(base: InlineTextStyle, add: "bold" | "italic" | "mono"): InlineTextStyle {
  if (add === "mono") return "mono";
  if (base === "mono") return "mono";
  if (add === "bold") {
    if (base === "italic" || base === "boldItalic") return "boldItalic";
    return "bold";
  }
  if (base === "bold" || base === "boldItalic") return "boldItalic";
  return "italic";
}

const HFILL_MARKER = "\u0000HFILL\u0000";

const NAMED_LATEX_COLORS: Record<string, RgbColor> = {
  black: [0.11, 0.12, 0.14],
  darkgray: [0.28, 0.30, 0.34],
  gray: [0.45, 0.48, 0.52],
  grey: [0.45, 0.48, 0.52],
  lightgray: [0.65, 0.68, 0.72],
  blue: [0.16, 0.36, 0.62],
  navy: [0.11, 0.24, 0.45],
  red: [0.72, 0.16, 0.16],
  green: [0.18, 0.48, 0.24],
  teal: [0.09, 0.44, 0.47],
  orange: [0.80, 0.40, 0.10],
  purple: [0.45, 0.22, 0.58],
};

function parseLatexColorSpec(model: string, spec: string): RgbColor | null {
  const m = model.trim().toLowerCase();
  const s = spec.trim();
  if (m === "html") {
    const hex = s.replace(/^#/, "");
    if (/^[0-9a-fA-F]{6}$/.test(hex)) {
      return [
        Number.parseInt(hex.slice(0, 2), 16) / 255,
        Number.parseInt(hex.slice(2, 4), 16) / 255,
        Number.parseInt(hex.slice(4, 6), 16) / 255,
      ];
    }
  } else if (m === "rgb") {
    const parts = s.split(",").map((p) => Number.parseFloat(p.trim()));
    if (parts.length === 3 && parts.every((v) => Number.isFinite(v))) {
      const is255 = model.trim() === "RGB" || parts.some((v) => v > 1);
      return [
        Math.max(0, Math.min(1, is255 ? parts[0] / 255 : parts[0])),
        Math.max(0, Math.min(1, is255 ? parts[1] / 255 : parts[1])),
        Math.max(0, Math.min(1, is255 ? parts[2] / 255 : parts[2])),
      ];
    }
  }
  return null;
}

function resolveNamedColor(
  name: string,
  palette?: Record<string, RgbColor>,
): RgbColor | undefined {
  const key = name.trim().toLowerCase();
  if (!key) return undefined;
  const baseKey = key.split("!")[0].trim();
  return palette?.[baseKey] ?? NAMED_LATEX_COLORS[baseKey] ?? MODERNCV_COLORS[baseKey];
}

function parseLengthToPt(raw: string): number | null {
  const m = /^([0-9]+(?:\.[0-9]+)?)\s*(cm|mm|in|pt)$/i.exec(raw.trim());
  if (!m) return null;
  const val = Number.parseFloat(m[1]);
  if (!Number.isFinite(val)) return null;
  const unit = m[2].toLowerCase();
  if (unit === "cm") return val * 28.3465;
  if (unit === "mm") return val * 2.83465;
  if (unit === "in") return val * 72;
  return val;
}

function sameColor(a?: RgbColor, b?: RgbColor): boolean {
  if (!a && !b) return true;
  if (!a || !b) return false;
  return a[0] === b[0] && a[1] === b[1] && a[2] === b[2];
}

function normalizePdfHref(raw: string): string | undefined {
  const cleaned = raw.trim().replace(/\\([%&_$#])/g, "$1");
  if (!cleaned) return undefined;
  if (/^(?:https?:|mailto:|tel:)/i.test(cleaned)) {
    return cleaned;
  }
  if (/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(cleaned)) {
    return `mailto:${cleaned}`;
  }
  if (/^(?:www\.|github\.com\/|linkedin\.com\/|[a-z0-9-]+\.[a-z]{2,}(?:\/|$))/i.test(cleaned)) {
    return `https://${cleaned}`;
  }
  return undefined;
}

function encodePdfUriLiteral(uri: string): string {
  const escaped = uri
    .replace(/\\/g, "\\\\")
    .replace(/\(/g, "\\(")
    .replace(/\)/g, "\\)")
    .replace(/[\r\n]/g, "");
  return `(${escaped})`;
}

function pushRun(
  runs: StyledTextRun[],
  text: string,
  style: InlineTextStyle,
  color?: RgbColor,
  fontSizeScale?: number,
  href?: string,
): void {
  if (!text) return;
  if (text === HFILL_MARKER || text === "\n") {
    runs.push({ text, style, color, fontSizeScale, href });
    return;
  }
  const normalized = text.replace(/[ \t\r]+/g, " ");
  const last = runs[runs.length - 1];
  if (
    last &&
    last.text !== HFILL_MARKER &&
    last.text !== "\n" &&
    !normalized.includes("\n") &&
    !last.text.includes("\n") &&
    last.style === style &&
    sameColor(last.color, color) &&
    last.fontSizeScale === fontSizeScale &&
    last.href === href
  ) {
    last.text += normalized;
  } else {
    runs.push({ text: normalized, style, color, fontSizeScale, href });
  }
}

const AUTO_LINK_RE =
  /(https?:\/\/[^\s,;)>\]]+|\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b|\b(?:github\.com|linkedin\.com|gitlab\.com)\/[A-Za-z0-9._~:/?#[\]@!$&'()*+,;=-]+|\b[a-z0-9-]+\.(?:com|dev|io|org|net|es|app)\b)/gi;

function pushPlainTextWithAutoLinks(
  runs: StyledTextRun[],
  chunk: string,
  style: InlineTextStyle,
  color: RgbColor | undefined,
  fontSizeScale: number | undefined,
  activeHref: string | undefined,
): void {
  if (activeHref) {
    pushRun(runs, chunk, style, color, fontSizeScale, activeHref);
    return;
  }
  AUTO_LINK_RE.lastIndex = 0;
  let lastIdx = 0;
  let match: RegExpExecArray | null;
  while ((match = AUTO_LINK_RE.exec(chunk)) !== null) {
    const token = match[0];
    const start = match.index;
    if (start > lastIdx) {
      pushRun(runs, chunk.slice(lastIdx, start), style, color, fontSizeScale);
    }
    const uri = normalizePdfHref(token);
    if (uri) {
      pushRun(runs, token, style, color, fontSizeScale, uri);
    } else {
      pushRun(runs, token, style, color, fontSizeScale);
    }
    lastIdx = start + token.length;
  }
  if (lastIdx < chunk.length) {
    pushRun(runs, chunk.slice(lastIdx), style, color, fontSizeScale);
  }
}

const SKIP_BRACED_MACROS = new Set([
  "hspace",
  "hspace*",
  "kern",
  "pagestyle",
  "thispagestyle",
  "pagenumbering",
  "label",
  "ref",
  "cite",
  "phantom",
  "hphantom",
  "vphantom",
]);

const SKIP_TWO_ARG_MACROS = new Set([
  "setlength",
  "addtolength",
  "renewcommand",
  "newcommand",
  "providecommand",
  "setcounter",
]);

export function parseInlineLatexRuns(
  raw: string,
  baseStyle: InlineTextStyle = "regular",
  options?: {
    colorPalette?: Record<string, RgbColor>;
    color?: RgbColor;
    fontSizeScale?: number;
    href?: string;
    isNested?: boolean;
  },
): StyledTextRun[] {
  const runs: StyledTextRun[] = [];
  const src = raw ?? "";
  const colorPalette = options?.colorPalette;
  let activeStyle: InlineTextStyle = baseStyle;
  let activeColor: RgbColor | undefined = options?.color;
  let activeScale: number | undefined = options?.fontSizeScale;
  const activeHref: string | undefined = options?.href;
  let i = 0;

  while (i < src.length) {
    const ch = src[i];
    if (ch === "\\") {
      const next = src[i + 1];
      if (next === "\\") {
        pushRun(runs, "\n", activeStyle, activeColor, activeScale);
        let cursor = i + 2;
        if (src[cursor] === "*") cursor++;
        const optSpacing = readOptionalBracketArg(src, cursor);
        if (optSpacing) {
          cursor = optSpacing.nextPos;
        }
        i = cursor;
        continue;
      }
      if (
        next === "%" ||
        next === "&" ||
        next === "_" ||
        next === "$" ||
        next === "#" ||
        next === "{" ||
        next === "}"
      ) {
        pushRun(runs, next, activeStyle, activeColor, activeScale);
        i += 2;
        continue;
      }
      if (next === ";" || next === "," || next === ":" || next === " ") {
        pushRun(runs, " ", activeStyle, activeColor, activeScale);
        i += 2;
        continue;
      }
      if (next === "!") {
        i += 2;
        continue;
      }
      if (next === "~") {
        pushRun(runs, "~", activeStyle, activeColor, activeScale);
        i += 2;
        continue;
      }
      const cmdMatch = /^\\([a-zA-Z]+\*?)/.exec(src.slice(i));
      if (cmdMatch) {
        const cmd = cmdMatch[1];
        let cursor = i + cmdMatch[0].length;
        if (cmd === "textbf" || cmd === "bf") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, upgradeStyle(activeStyle, "bold"), {
              colorPalette,
              color: activeColor,
              fontSizeScale: activeScale,
              isNested: true,
            })) {
              pushRun(runs, r.text, r.style, r.color, r.fontSizeScale);
            }
            i = arg.nextPos;
            continue;
          }
          activeStyle = upgradeStyle(activeStyle, "bold");
          i = cursor;
          continue;
        }
        if (cmd === "bfseries") {
          activeStyle = upgradeStyle(activeStyle, "bold");
          i = cursor;
          continue;
        }
        if (cmd === "textit" || cmd === "emph" || cmd === "it") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, upgradeStyle(activeStyle, "italic"), {
              colorPalette,
              color: activeColor,
              fontSizeScale: activeScale,
              isNested: true,
            })) {
              pushRun(runs, r.text, r.style, r.color, r.fontSizeScale);
            }
            i = arg.nextPos;
            continue;
          }
          activeStyle = upgradeStyle(activeStyle, "italic");
          i = cursor;
          continue;
        }
        if (cmd === "itshape" || cmd === "em") {
          activeStyle = upgradeStyle(activeStyle, "italic");
          i = cursor;
          continue;
        }
        if (cmd === "texttt") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, upgradeStyle(activeStyle, "mono"), {
              colorPalette,
              color: activeColor,
              fontSizeScale: activeScale,
              isNested: true,
            })) {
              pushRun(runs, r.text, r.style, r.color, r.fontSizeScale);
            }
            i = arg.nextPos;
            continue;
          }
        }
        if (cmd === "ttfamily") {
          activeStyle = upgradeStyle(activeStyle, "mono");
          i = cursor;
          continue;
        }
        if (cmd === "Huge" || cmd === "huge") {
          activeScale = 1.75;
          i = cursor;
          continue;
        }
        if (cmd === "LARGE") {
          activeScale = 1.6;
          i = cursor;
          continue;
        }
        if (cmd === "Large") {
          activeScale = 1.45;
          i = cursor;
          continue;
        }
        if (cmd === "large") {
          activeScale = 1.12;
          i = cursor;
          continue;
        }
        if (cmd === "normalsize") {
          activeScale = 1.0;
          i = cursor;
          continue;
        }
        if (cmd === "small") {
          activeScale = 0.92;
          i = cursor;
          continue;
        }
        if (cmd === "footnotesize" || cmd === "scriptsize" || cmd === "tiny") {
          activeScale = 0.85;
          i = cursor;
          continue;
        }
        if (cmd === "MakeUppercase" || cmd === "uppercase") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, activeStyle, {
              colorPalette,
              color: activeColor,
              fontSizeScale: activeScale,
              isNested: true,
            })) {
              pushRun(runs, r.text.toUpperCase(), r.style, r.color, r.fontSizeScale);
            }
            i = arg.nextPos;
            continue;
          }
        }
        if (cmd === "underline" || cmd === "mbox" || cmd === "textrm" || cmd === "textsf" || cmd === "textsc") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, activeStyle, {
              colorPalette,
              color: activeColor,
              fontSizeScale: activeScale,
              isNested: true,
            })) {
              pushRun(runs, r.text, r.style, r.color, r.fontSizeScale);
            }
            i = arg.nextPos;
            continue;
          }
        }
        if (cmd === "href") {
          const urlArg = readBracedArg(src, cursor);
          if (urlArg) {
            const labelArg = readBracedArg(src, urlArg.nextPos);
            if (labelArg) {
              const resolvedHref = normalizePdfHref(urlArg.value) ?? activeHref;
              const inner = labelArg.value.trim() ? labelArg.value : urlArg.value;
              for (const r of parseInlineLatexRuns(inner, activeStyle, {
                colorPalette,
                color: activeColor,
                fontSizeScale: activeScale,
                href: resolvedHref,
                isNested: true,
              })) {
                pushRun(runs, r.text, r.style, r.color, r.fontSizeScale, r.href ?? resolvedHref);
              }
              i = labelArg.nextPos;
              continue;
            }
          }
        }
        if (cmd === "url") {
          const urlArg = readBracedArg(src, cursor);
          if (urlArg) {
            const trimmedUrl = urlArg.value.trim();
            const resolvedHref = normalizePdfHref(trimmedUrl) ?? activeHref;
            pushRun(runs, trimmedUrl, activeStyle, activeColor, activeScale, resolvedHref);
            i = urlArg.nextPos;
            continue;
          }
        }
        if (cmd === "vspace" || cmd === "vspace*") {
          const spaceArg = readBracedArg(src, cursor);
          if (runs.length > 0 && runs[runs.length - 1].text !== "\n") {
            pushRun(runs, "\n", activeStyle, activeColor, activeScale);
          }
          i = spaceArg ? spaceArg.nextPos : cursor;
          continue;
        }
        if (cmd === "smallskip" || cmd === "medskip" || cmd === "bigskip") {
          if (runs.length > 0 && runs[runs.length - 1].text !== "\n") {
            pushRun(runs, "\n", activeStyle, activeColor, activeScale);
          }
          i = cursor;
          continue;
        }
        if (cmd === "textbullet") {
          pushRun(runs, "•", activeStyle, activeColor, activeScale);
          i = cursor;
          continue;
        }
        if (cmd === "quad" || cmd === "qquad" || cmd === "enspace" || cmd === "thinspace") {
          pushRun(runs, "  ", activeStyle, activeColor, activeScale);
          i = cursor;
          continue;
        }
        if (cmd === "hfill") {
          pushRun(runs, HFILL_MARKER, activeStyle, activeColor, activeScale);
          i = cursor;
          continue;
        }
        if (cmd === "newline" || cmd === "par") {
          pushRun(runs, "\n", activeStyle, activeColor, activeScale);
          i = cursor;
          continue;
        }
        if (cmd === "color") {
          const optModel = readOptionalBracketArg(src, cursor);
          if (optModel) cursor = optModel.nextPos;
          const colorArg = readBracedArg(src, cursor);
          if (colorArg) {
            const resolved = optModel
              ? parseLatexColorSpec(optModel.value, colorArg.value)
              : resolveNamedColor(colorArg.value, colorPalette);
            if (resolved) {
              activeColor = resolved;
            }
            i = colorArg.nextPos;
            continue;
          }
        }
        if (cmd === "textcolor") {
          const optModel = readOptionalBracketArg(src, cursor);
          if (optModel) cursor = optModel.nextPos;
          const colorArg = readBracedArg(src, cursor);
          if (colorArg) {
            const textArg = readBracedArg(src, colorArg.nextPos);
            if (textArg) {
              const resolved = optModel
                ? parseLatexColorSpec(optModel.value, colorArg.value)
                : resolveNamedColor(colorArg.value, colorPalette);
              for (const r of parseInlineLatexRuns(textArg.value, activeStyle, {
                colorPalette,
                color: resolved ?? activeColor,
                fontSizeScale: activeScale,
                isNested: true,
              })) {
                pushRun(runs, r.text, r.style, r.color, r.fontSizeScale);
              }
              i = textArg.nextPos;
              continue;
            }
          }
        }
        if (cmd === "raisebox") {
          const dimArg = readBracedArg(src, cursor);
          if (dimArg) {
            cursor = dimArg.nextPos;
            const opt1 = readOptionalBracketArg(src, cursor);
            if (opt1) cursor = opt1.nextPos;
            const opt2 = readOptionalBracketArg(src, cursor);
            if (opt2) cursor = opt2.nextPos;
            const contentArg = readBracedArg(src, cursor);
            if (contentArg) {
              for (const r of parseInlineLatexRuns(contentArg.value, activeStyle, {
                colorPalette,
                color: activeColor,
                fontSizeScale: activeScale,
                isNested: true,
              })) {
                pushRun(runs, r.text, r.style, r.color, r.fontSizeScale);
              }
              i = contentArg.nextPos;
              continue;
            }
          }
        }
        if (SKIP_BRACED_MACROS.has(cmd)) {
          const opt = readOptionalBracketArg(src, cursor);
          if (opt) cursor = opt.nextPos;
          const arg = readBracedArg(src, cursor, false);
          i = arg ? arg.nextPos : cursor;
          continue;
        }
        if (SKIP_TWO_ARG_MACROS.has(cmd)) {
          const opt = readOptionalBracketArg(src, cursor);
          if (opt) cursor = opt.nextPos;
          const a1 = readBracedArg(src, cursor, false);
          if (a1) cursor = a1.nextPos;
          const a2 = readBracedArg(src, cursor, false);
          if (a2) cursor = a2.nextPos;
          i = cursor;
          continue;
        }
        // FontAwesome icons (\faEnvelope, \faGlobe, \faGithub, \faLinkedin, \faMapMarker*, etc.)
        if (/^fa[A-Z]/.test(cmd)) {
          const opt = readOptionalBracketArg(src, cursor);
          if (opt) cursor = opt.nextPos;
          i = cursor;
          continue;
        }
        // Generic unknown formatting macro: skip optional [..] and expand or skip
        const opt = readOptionalBracketArg(src, cursor);
        if (opt) cursor = opt.nextPos;
        const brace = readBracedArg(src, cursor, false);
        if (brace) {
          for (const r of parseInlineLatexRuns(brace.value, activeStyle, {
            colorPalette,
            color: activeColor,
            fontSizeScale: activeScale,
            isNested: true,
          })) {
            pushRun(runs, r.text, r.style, r.color, r.fontSizeScale);
          }
          i = brace.nextPos;
          continue;
        }
        // Standalone switch like \small, \bfseries, \newline
        i = cursor;
        continue;
      }
      i++;
      continue;
    }

    if (ch === "{") {
      const group = readBracedArg(src, i);
      if (group) {
        for (const r of parseInlineLatexRuns(group.value, activeStyle, {
          colorPalette,
          color: activeColor,
          fontSizeScale: activeScale,
          href: activeHref,
          isNested: true,
        })) {
          pushRun(runs, r.text, r.style, r.color, r.fontSizeScale, r.href ?? activeHref);
        }
        i = group.nextPos;
        continue;
      }
      i++;
      continue;
    }

    if (ch === "}") {
      i++;
      continue;
    }

    if (ch === "~") {
      pushRun(runs, " ", activeStyle, activeColor, activeScale);
      i++;
      continue;
    }

    if (src.startsWith("---", i)) {
      pushRun(runs, "—", activeStyle, activeColor, activeScale);
      i += 3;
      continue;
    }
    if (src.startsWith("--", i)) {
      pushRun(runs, "–", activeStyle, activeColor, activeScale);
      i += 2;
      continue;
    }

    // Consume plain text until next special character
    let end = i + 1;
    while (
      end < src.length &&
      src[end] !== "\\" &&
      src[end] !== "{" &&
      src[end] !== "}" &&
      src[end] !== "~" &&
      !src.startsWith("--", end)
    ) {
      end++;
    }
    pushPlainTextWithAutoLinks(
      runs,
      src.slice(i, end),
      activeStyle,
      activeColor,
      activeScale,
      activeHref,
    );
    i = end;
  }

  // Only trim outer boundary spaces on the top-level call so spaces around nested groups/macros are preserved
  if (!options?.isNested && runs.length > 0) {
    runs[0].text = runs[0].text.replace(/^[ \t]+/, "");
    runs[runs.length - 1].text = runs[runs.length - 1].text.replace(/[ \t]+$/, "");
  }
  return runs.filter((r) => r.text.length > 0);
}

function unescapeLatexText(raw: string): string {
  return parseInlineLatexRuns(raw)
    .map((r) => (r.text === HFILL_MARKER ? " " : r.text))
    .join("")
    .replace(/[ \t]+/g, " ")
    .trim();
}

function extractCvMetadata(cleanSource: string): CvHeaderMetadata {
  const docClassMatch = /\\documentclass(?:\[[^\]]*\])?\{([^}]*)\}/.exec(cleanSource);
  const rawClass = docClassMatch ? docClassMatch[1].trim().toLowerCase() : "article";
  const docClass: "moderncv" | "article" = rawClass === "moderncv" ? "moderncv" : "article";

  const styleCmds = findCommandArgs(cleanSource, "moderncvstyle", 1, true);
  const rawStyle = styleCmds.length > 0 ? styleCmds[0].args[0].trim().toLowerCase() : "banking";
  const cvStyle: CvLayoutStyle =
    rawStyle === "classic" || rawStyle === "casual" ? rawStyle : "banking";

  const colorCmds = findCommandArgs(cleanSource, "moderncvcolor", 1, false);
  const cvColor = colorCmds.length > 0 ? colorCmds[0].args[0].trim().toLowerCase() : "blue";

  const customColors: Record<string, RgbColor> = {};
  for (const def of findCommandArgs(cleanSource, "definecolor", 3, false)) {
    const colorName = def.args[0].trim().toLowerCase();
    const parsed = parseLatexColorSpec(def.args[1], def.args[2]);
    if (colorName && parsed) {
      customColors[colorName] = parsed;
    }
  }

  const uppercaseSections =
    /\\titleformat\b[\s\S]{0,200}\\(?:MakeUppercase|uppercase)\b/i.test(cleanSource);

  let marginX = 48;
  let marginY = 48;
  const geomPkgMatch = /\\usepackage\[([^\]]*)\]\{geometry\}/.exec(cleanSource);
  if (geomPkgMatch) {
    const opts = geomPkgMatch[1];
    const scaleMatch = /\bscale\s*=\s*([0-9.]+)/i.exec(opts);
    if (scaleMatch) {
      const scale = Number.parseFloat(scaleMatch[1]);
      if (Number.isFinite(scale) && scale >= 0.5 && scale <= 0.96) {
        marginX = Math.max(28, Math.min(68, Math.round((595 * (1 - scale)) / 2)));
      }
    }
    const marginMatch = /\b(?:hmargin|left|margin)\s*=\s*([0-9.]+\s*(?:cm|mm|in|pt))/i.exec(opts);
    if (marginMatch) {
      const pt = parseLengthToPt(marginMatch[1]);
      if (pt !== null) {
        marginX = Math.max(24, Math.min(68, Math.round(pt)));
      }
    }
    const vMarginMatch = /\b(?:vmargin|top|margin)\s*=\s*([0-9.]+\s*(?:cm|mm|in|pt))/i.exec(opts);
    if (vMarginMatch) {
      const pt = parseLengthToPt(vMarginMatch[1]);
      if (pt !== null) {
        marginY = Math.max(24, Math.min(68, Math.round(pt)));
      }
    }
  }

  const nameCmds = findCommandArgs(cleanSource, "name", 2, false);
  const firstNameCmds = findCommandArgs(cleanSource, "firstname", 1, false);
  const familyNameCmds = findCommandArgs(cleanSource, "familyname", 1, false);
  let fullName = "";
  if (nameCmds.length > 0) {
    fullName = [
      unescapeLatexText(nameCmds[0].args[0]),
      unescapeLatexText(nameCmds[0].args[1]),
    ]
      .filter(Boolean)
      .join(" ");
  } else if (firstNameCmds.length > 0 || familyNameCmds.length > 0) {
    fullName = [
      firstNameCmds[0] ? unescapeLatexText(firstNameCmds[0].args[0]) : "",
      familyNameCmds[0] ? unescapeLatexText(familyNameCmds[0].args[0]) : "",
    ]
      .filter(Boolean)
      .join(" ");
  }

  const titleCmds = findCommandArgs(cleanSource, "title", 1, false);
  const title = titleCmds.length > 0 ? unescapeLatexText(titleCmds[0].args[0]) : undefined;

  const addressCmds = findCommandArgs(cleanSource, "address", 3, false);
  let address: string | undefined;
  if (addressCmds.length > 0) {
    address = addressCmds[0].args
      .map((a) => unescapeLatexText(a))
      .filter(Boolean)
      .join(", ");
  } else {
    const address2 = findCommandArgs(cleanSource, "address", 2, false);
    if (address2.length > 0) {
      address = address2[0].args
        .map((a) => unescapeLatexText(a))
        .filter(Boolean)
        .join(", ");
    }
  }

  const phones = findCommandArgs(cleanSource, "phone", 1, true)
    .map((m) => unescapeLatexText(m.args[0]))
    .filter(Boolean);

  const emailCmds = findCommandArgs(cleanSource, "email", 1, false);
  const email = emailCmds.length > 0 ? unescapeLatexText(emailCmds[0].args[0]) : undefined;

  const homepageCmds = findCommandArgs(cleanSource, "homepage", 1, false);
  const homepage =
    homepageCmds.length > 0 ? unescapeLatexText(homepageCmds[0].args[0]) : undefined;

  const socials = findCommandArgs(cleanSource, "social", 1, true)
    .map((m) => ({
      network: (m.opt ?? "").trim().toLowerCase(),
      handle: unescapeLatexText(m.args[0]),
    }))
    .filter((s) => s.handle.length > 0);

  const extraCmds = findCommandArgs(cleanSource, "extrainfo", 1, false);
  const extrainfo =
    extraCmds.length > 0 ? unescapeLatexText(extraCmds[0].args[0]) : undefined;

  const authorCmds = findCommandArgs(cleanSource, "author", 1, false);
  const author = authorCmds.length > 0 ? unescapeLatexText(authorCmds[0].args[0]) : undefined;

  const dateCmds = findCommandArgs(cleanSource, "date", 1, false);
  const date = dateCmds.length > 0 ? unescapeLatexText(dateCmds[0].args[0]) : undefined;

  return {
    docClass,
    cvStyle,
    cvColor,
    marginX,
    marginY,
    customColors,
    uppercaseSections,
    name: fullName,
    title,
    address,
    phones,
    email,
    homepage,
    socials,
    extrainfo,
    author,
    date,
  };
}

export function parseLatexToDocumentBlocks(texSource: string): LatexDocBlock[] {
  const cleanAll = stripLatexComments(texSource);
  const metadata = extractCvMetadata(cleanAll);
  const blocks: LatexDocBlock[] = [];

  if (metadata.docClass === "article" && metadata.title) {
    blocks.push({
      kind: "title",
      title: metadata.title,
      author: metadata.author,
      date: metadata.date,
    });
  }

  const beginIdx = cleanAll.indexOf("\\begin{document}");
  const endIdx = cleanAll.indexOf("\\end{document}");
  const body =
    beginIdx !== -1
      ? cleanAll.slice(
          beginIdx + "\\begin{document}".length,
          endIdx > beginIdx ? endIdx : undefined,
        )
      : cleanAll;

  let paraBuffer = "";
  let inCenter = false;
  const flushPara = () => {
    const trimmed = paraBuffer.trim();
    paraBuffer = "";
    if (!trimmed) return;
    if (unescapeLatexText(trimmed)) {
      blocks.push({ kind: "paragraph", text: trimmed, ...(inCenter ? { centered: true } : {}) });
    }
  };

  let i = 0;
  while (i < body.length) {
    // Blank line flushes paragraph
    if (body[i] === "\n") {
      let j = i + 1;
      while (j < body.length && (body[j] === " " || body[j] === "\t")) j++;
      if (j < body.length && body[j] === "\n") {
        flushPara();
        i = j + 1;
        continue;
      }
      if (paraBuffer.length > 0) {
        paraBuffer += " ";
      }
      i++;
      continue;
    }

    if (body[i] === "\\") {
      const cmdMatch = /^\\([a-zA-Z]+\*?)/.exec(body.slice(i));
      if (cmdMatch) {
        const cmd = cmdMatch[1];
        let cursor = i + cmdMatch[0].length;

        if (cmd === "makecvtitle") {
          flushPara();
          blocks.push({ kind: "cv_header", metadata });
          i = cursor;
          continue;
        }
        if (cmd === "maketitle") {
          flushPara();
          if (metadata.docClass === "moderncv") {
            blocks.push({ kind: "cv_header", metadata });
          } else if (!blocks.some((b) => b.kind === "title") && (metadata.title || metadata.name)) {
            blocks.push({
              kind: "title",
              title: metadata.title || metadata.name,
              author: metadata.author,
              date: metadata.date,
            });
          }
          i = cursor;
          continue;
        }

        // Metadata commands placed inside document body should be skipped as paragraph text
        if (
          cmd === "name" ||
          cmd === "firstname" ||
          cmd === "familyname" ||
          cmd === "title" ||
          cmd === "address" ||
          cmd === "phone" ||
          cmd === "email" ||
          cmd === "homepage" ||
          cmd === "social" ||
          cmd === "extrainfo" ||
          cmd === "moderncvstyle" ||
          cmd === "moderncvcolor" ||
          cmd === "author" ||
          cmd === "date"
        ) {
          flushPara();
          const opt = readOptionalBracketArg(body, cursor);
          if (opt) cursor = opt.nextPos;
          const arity = cmd === "address" ? 3 : cmd === "name" ? 2 : 1;
          for (let a = 0; a < arity; a++) {
            const arg = readBracedArg(body, cursor, a < arity - 1);
            if (!arg) break;
            cursor = arg.nextPos;
          }
          i = cursor;
          continue;
        }

        if (cmd === "begin" || cmd === "end") {
          const envArg = readBracedArg(body, cursor);
          if (envArg) {
            const envName = envArg.value.trim();
            if (
              envName === "itemize" ||
              envName === "enumerate" ||
              envName === "description" ||
              envName === "center"
            ) {
              flushPara();
              if (envName === "center") {
                inCenter = cmd === "begin";
              }
              cursor = envArg.nextPos;
              const opt = readOptionalBracketArg(body, cursor);
              if (opt && cmd === "begin") cursor = opt.nextPos;
              i = cursor;
              continue;
            }
          }
        }

        if (cmd === "vspace" || cmd === "hspace" || cmd === "newpage" || cmd === "clearpage") {
          flushPara();
          const star = body[cursor] === "*" ? 1 : 0;
          cursor += star;
          const arg = readBracedArg(body, cursor, false);
          i = arg ? arg.nextPos : cursor;
          continue;
        }

        if (cmd === "hrule" || cmd === "rule") {
          flushPara();
          if (cmd === "rule") {
            const opt = readOptionalBracketArg(body, cursor);
            if (opt) cursor = opt.nextPos;
            const w = readBracedArg(body, cursor, false);
            if (w) cursor = w.nextPos;
            const h = readBracedArg(body, cursor, false);
            if (h) cursor = h.nextPos;
          }
          blocks.push({ kind: "rule" });
          i = cursor;
          continue;
        }

        if (cmd === "section" || cmd === "section*" || cmd === "subsection" || cmd === "subsection*") {
          const opt = readOptionalBracketArg(body, cursor);
          if (opt) cursor = opt.nextPos;
          const arg = readBracedArg(body, cursor);
          if (arg) {
            flushPara();
            blocks.push({
              kind: "section",
              level: cmd.startsWith("section") ? 1 : 2,
              text: unescapeLatexText(arg.value),
            });
            i = arg.nextPos;
            continue;
          }
        }

        if (cmd === "cvitem" || cmd === "cvitemwithcomment") {
          const opt = readOptionalBracketArg(body, cursor);
          if (opt) cursor = opt.nextPos;
          const labelArg = readBracedArg(body, cursor);
          if (labelArg) {
            const valArg = readBracedArg(body, labelArg.nextPos);
            if (valArg) {
              flushPara();
              let nextCursor = valArg.nextPos;
              let extraVal: string | undefined;
              const thirdArg = readBracedArg(body, nextCursor, false);
              if (thirdArg) {
                extraVal = thirdArg.value.trim();
                nextCursor = thirdArg.nextPos;
              }
              blocks.push({
                kind: "cv_item",
                label: unescapeLatexText(labelArg.value),
                value: valArg.value.trim(),
                extra: extraVal || undefined,
              });
              i = nextCursor;
              continue;
            }
          }
        }

        if (cmd === "cventry") {
          const opt = readOptionalBracketArg(body, cursor);
          if (opt) cursor = opt.nextPos;
          const args: string[] = [];
          let cur = cursor;
          for (let k = 0; k < 6; k++) {
            const a = readBracedArg(body, cur);
            if (!a) break;
            args.push(a.value.trim());
            cur = a.nextPos;
          }
          if (args.length >= 2) {
            flushPara();
            blocks.push({
              kind: "cv_entry",
              years: unescapeLatexText(args[0] ?? ""),
              title: args[1] ?? "",
              institution: args[2] ?? "",
              city: args[3] ? unescapeLatexText(args[3]) : undefined,
              grade: args[4] ? unescapeLatexText(args[4]) : undefined,
              description: args[5] ?? undefined,
            });
            i = cur;
            continue;
          }
        }

        if (cmd === "cvdoubleitem") {
          const opt = readOptionalBracketArg(body, cursor);
          if (opt) cursor = opt.nextPos;
          const args: string[] = [];
          let cur = cursor;
          for (let k = 0; k < 4; k++) {
            const a = readBracedArg(body, cur);
            if (!a) break;
            args.push(a.value.trim());
            cur = a.nextPos;
          }
          if (args.length === 4) {
            flushPara();
            blocks.push({
              kind: "cv_double_item",
              leftLabel: unescapeLatexText(args[0]),
              leftValue: args[1],
              rightLabel: unescapeLatexText(args[2]),
              rightValue: args[3],
            });
            i = cur;
            continue;
          }
        }

        if (cmd === "cvlistitem" || cmd === "cvlistdoubleitem") {
          const opt = readOptionalBracketArg(body, cursor);
          if (opt) cursor = opt.nextPos;
          const a1 = readBracedArg(body, cursor);
          if (a1) {
            flushPara();
            let cur = a1.nextPos;
            const items = [a1.value.trim()];
            if (cmd === "cvlistdoubleitem") {
              const a2 = readBracedArg(body, cur);
              if (a2) {
                items.push(a2.value.trim());
                cur = a2.nextPos;
              }
            }
            for (const item of items) {
              if (unescapeLatexText(item)) {
                blocks.push({ kind: "list_item", text: item });
              }
            }
            i = cur;
            continue;
          }
        }

        if (cmd === "item") {
          flushPara();
          const opt = readOptionalBracketArg(body, cursor);
          if (opt) cursor = opt.nextPos;
          // Read until next \item, \end{itemize}, \end{enumerate}, \section, or blank line
          let endItem = cursor;
          let braceDepth = 0;
          while (endItem < body.length) {
            if (body[endItem] === "\\") {
              if (braceDepth === 0) {
                const lookahead = /^\\(?:item|end\{(?:itemize|enumerate|description)\}|section|subsection|cvitem|cventry)/.exec(
                  body.slice(endItem),
                );
                if (lookahead) break;
              }
              endItem += 2;
              continue;
            }
            if (body[endItem] === "{") braceDepth++;
            else if (body[endItem] === "}" && braceDepth > 0) braceDepth--;
            else if (body[endItem] === "\n" && braceDepth === 0) {
              let k = endItem + 1;
              while (k < body.length && (body[k] === " " || body[k] === "\t")) k++;
              if (k < body.length && body[k] === "\n") break;
            }
            endItem++;
          }
          const itemRaw = body.slice(cursor, endItem).trim();
          if (unescapeLatexText(itemRaw)) {
            blocks.push({ kind: "list_item", text: itemRaw });
          }
          i = endItem;
          continue;
        }

        if (cmd === "noindent") {
          i = cursor;
          continue;
        }
      }
    }

    paraBuffer += body[i];
    i++;
  }
  flushPara();

  // If moderncv had metadata but no \makecvtitle block was emitted, prepend cv_header
  if (
    metadata.docClass === "moderncv" &&
    !blocks.some((b) => b.kind === "cv_header") &&
    (metadata.name || metadata.title)
  ) {
    blocks.unshift({ kind: "cv_header", metadata });
  }

  return blocks;
}

const WIN_ANSI_EXTRA: Record<number, number> = {
  0x20ac: 0x80,
  0x201a: 0x82,
  0x0192: 0x83,
  0x201e: 0x84,
  0x2026: 0x85,
  0x2020: 0x86,
  0x2021: 0x87,
  0x02c6: 0x88,
  0x2030: 0x89,
  0x0160: 0x8a,
  0x2039: 0x8b,
  0x0152: 0x8c,
  0x017d: 0x8e,
  0x2018: 0x91,
  0x2019: 0x92,
  0x201c: 0x93,
  0x201d: 0x94,
  0x2022: 0x95,
  0x2013: 0x96,
  0x2014: 0x97,
  0x02dc: 0x98,
  0x2122: 0x99,
  0x0161: 0x9a,
  0x203a: 0x9b,
  0x0153: 0x9c,
  0x017e: 0x9e,
  0x0178: 0x9f,
};

function encodePdfWinAnsiLiteral(text: string): string {
  let out = "(";
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (code === 0x28 || code === 0x29 || code === 0x5c) {
      out += `\\${text[i]}`;
      continue;
    }
    if (code >= 0x20 && code <= 0x7e) {
      out += text[i];
      continue;
    }
    const byteCode =
      code >= 0xa0 && code <= 0xff
        ? code
        : (WIN_ANSI_EXTRA[code] ?? 0x3f);
    out += `\\${byteCode.toString(8).padStart(3, "0")}`;
  }
  return `${out})`;
}

type PdfFontId = "F1" | "F2" | "F3" | "F4" | "F5";

function fontIdForStyle(style: InlineTextStyle): PdfFontId {
  switch (style) {
    case "bold":
      return "F2";
    case "italic":
      return "F3";
    case "boldItalic":
      return "F4";
    case "mono":
      return "F5";
    default:
      return "F1";
  }
}

function charWidthUnits(ch: string, style: InlineTextStyle): number {
  if (style === "mono") return 600;
  const boldFactor = style === "bold" || style === "boldItalic" ? 1.06 : 1.0;
  let base = 540;
  if (ch === " ") base = 278;
  else if ("iljtf.,:;!'|".includes(ch)) base = 278;
  else if ("rI()[]-/–".includes(ch)) base = 340;
  else if ("mwMW@%&—".includes(ch)) base = 860;
  else if (ch >= "A" && ch <= "Z") base = 690;
  else if (ch >= "0" && ch <= "9") base = 556;
  else if (ch === "•") base = 360;
  return base * boldFactor;
}

function measureTextWidth(text: string, style: InlineTextStyle, fontSize: number): number {
  let sum = 0;
  for (let i = 0; i < text.length; i++) {
    sum += charWidthUnits(text[i], style);
  }
  return (sum / 1000) * fontSize;
}

function measureRunsWidth(runs: StyledTextRun[], fontSize: number): number {
  let total = 0;
  for (const run of runs) {
    if (run.text === HFILL_MARKER) continue;
    const effSize = fontSize * (run.fontSizeScale ?? 1);
    total += measureTextWidth(run.text, run.style, effSize);
  }
  return total;
}

interface StyledToken {
  text: string;
  style: InlineTextStyle;
  color?: RgbColor;
  fontSizeScale?: number;
  href?: string;
  isSpace: boolean;
  isNewline: boolean;
  isHfill: boolean;
}

function tokenizeStyledRuns(runs: StyledTextRun[]): StyledToken[] {
  const tokens: StyledToken[] = [];
  for (const run of runs) {
    if (run.text === HFILL_MARKER) {
      tokens.push({
        text: HFILL_MARKER,
        style: run.style,
        color: run.color,
        fontSizeScale: run.fontSizeScale,
        href: run.href,
        isSpace: false,
        isNewline: false,
        isHfill: true,
      });
      continue;
    }
    const parts = run.text.split(/(\n|[ \t]+)/);
    for (const part of parts) {
      if (!part) continue;
      if (part === "\n") {
        tokens.push({
          text: "\n",
          style: run.style,
          color: run.color,
          fontSizeScale: run.fontSizeScale,
          href: run.href,
          isSpace: false,
          isNewline: true,
          isHfill: false,
        });
      } else if (/^[ \t]+$/.test(part)) {
        tokens.push({
          text: " ",
          style: run.style,
          color: run.color,
          fontSizeScale: run.fontSizeScale,
          href: run.href,
          isSpace: true,
          isNewline: false,
          isHfill: false,
        });
      } else {
        tokens.push({
          text: part,
          style: run.style,
          color: run.color,
          fontSizeScale: run.fontSizeScale,
          href: run.href,
          isSpace: false,
          isNewline: false,
          isHfill: false,
        });
      }
    }
  }
  return tokens;
}

function wrapStyledRuns(
  runs: StyledTextRun[],
  maxWidthPt: number,
  fontSize: number,
): StyledTextRun[][] {
  const tokens = tokenizeStyledRuns(runs);
  if (tokens.length === 0) return [];

  const lines: StyledTextRun[][] = [];
  let currentTokens: StyledToken[] = [];
  let currentWidth = 0;

  const commitLine = () => {
    while (currentTokens.length > 0 && currentTokens[currentTokens.length - 1].isSpace) {
      currentTokens.pop();
    }
    while (currentTokens.length > 0 && currentTokens[0].isSpace) {
      currentTokens.shift();
    }
    const lineRuns: StyledTextRun[] = [];
    for (const tok of currentTokens) {
      const last = lineRuns[lineRuns.length - 1];
      if (
        last &&
        !tok.isHfill &&
        last.text !== HFILL_MARKER &&
        last.style === tok.style &&
        sameColor(last.color, tok.color) &&
        last.fontSizeScale === tok.fontSizeScale &&
        last.href === tok.href
      ) {
        last.text += tok.text;
      } else {
        lineRuns.push({
          text: tok.text,
          style: tok.style,
          color: tok.color,
          fontSizeScale: tok.fontSizeScale,
          href: tok.href,
        });
      }
    }
    if (lineRuns.length > 0) {
      lines.push(lineRuns);
    }
    currentTokens = [];
    currentWidth = 0;
  };

  for (const tok of tokens) {
    if (tok.isNewline) {
      commitLine();
      continue;
    }
    if (tok.isHfill) {
      currentTokens.push(tok);
      continue;
    }
    if (tok.isSpace && currentTokens.length === 0) {
      continue;
    }
    const effSize = fontSize * (tok.fontSizeScale ?? 1);
    const w = measureTextWidth(tok.text, tok.style, effSize);
    if (!tok.isSpace && currentTokens.length > 0 && currentWidth + w > maxWidthPt) {
      commitLine();
    }
    if (tok.isSpace && currentTokens.length === 0) {
      continue;
    }
    currentTokens.push(tok);
    currentWidth += w;
  }
  commitLine();
  return lines;
}

const MODERNCV_COLORS: Record<string, RgbColor> = {
  blue: [0.22, 0.45, 0.70],
  orange: [0.84, 0.44, 0.10],
  green: [0.20, 0.54, 0.24],
  red: [0.74, 0.16, 0.16],
  purple: [0.47, 0.23, 0.60],
  grey: [0.38, 0.40, 0.44],
  black: [0.12, 0.13, 0.15],
  burgundy: [0.54, 0.12, 0.22],
};

function resolveCvAccentRgb(colorName?: string): RgbColor {
  const key = (colorName ?? "blue").trim().toLowerCase();
  return MODERNCV_COLORS[key] ?? MODERNCV_COLORS.blue;
}

function rgbFillCmd(rgb: RgbColor): string {
  return `${rgb[0].toFixed(3)} ${rgb[1].toFixed(3)} ${rgb[2].toFixed(3)} rg`;
}

function rgbStrokeCmd(rgb: RgbColor): string {
  return `${rgb[0].toFixed(3)} ${rgb[1].toFixed(3)} ${rgb[2].toFixed(3)} RG`;
}

function formatSocialDisplay(s: { network: string; handle: string }): string {
  if (s.network === "linkedin") return `in ${s.handle}`;
  if (s.network === "github") return `gh ${s.handle}`;
  if (s.network === "twitter" || s.network === "x") return `@${s.handle.replace(/^@/, "")}`;
  return s.network ? `${s.network}: ${s.handle}` : s.handle;
}

/**
 * Deterministic pure-TypeScript PDF 1.4 compiler used as an instant browser engine
 * with high-fidelity support for `moderncv` (banking, classic, casual) and `article` (0 Cloud Run RAM).
 */
export function compileLatexToPdfFallback(texSource: string): Uint8Array {
  const docMeta = extractCvMetadata(stripLatexComments(texSource));
  const blocks = parseLatexToDocumentBlocks(texSource);
  const pageWidth = 595;
  const pageHeight = 842;

  const headerBlock = blocks.find((b) => b.kind === "cv_header") as
    | Extract<LatexDocBlock, { kind: "cv_header" }>
    | undefined;
  const cvMeta = headerBlock?.metadata ?? docMeta;
  const isModernCv = cvMeta.docClass === "moderncv";
  const cvStyle: CvLayoutStyle = cvMeta.cvStyle ?? "banking";
  const colorPalette = cvMeta.customColors ?? {};
  const hasCustomPrimary = Boolean(colorPalette.primary);
  const accentRgb = colorPalette.primary ?? resolveCvAccentRgb(cvMeta.cvColor);
  const marginX = cvMeta.marginX ?? 48;
  const marginY = cvMeta.marginY ?? 48;
  const isCompactCv = !isModernCv && (marginX <= 44 || marginY <= 44 || hasCustomPrimary);
  const contentWidth = pageWidth - marginX * 2;
  const topY = pageHeight - marginY;
  const minY = Math.max(24, marginY - 4);

  const inkDark: RgbColor = colorPalette.text ?? [0.11, 0.12, 0.14];
  const inkHeading: RgbColor = colorPalette.primary ?? [0.16, 0.18, 0.21];
  const inkMuted: RgbColor = colorPalette.muted ?? [0.38, 0.40, 0.44];

  const pages: string[][] = [[]];
  const pageAnnots: PdfLinkAnnotation[][] = [[]];
  let cursorY = topY;

  const ensureSpace = (needed: number) => {
    if (cursorY - needed < minY) {
      pages.push([]);
      pageAnnots.push([]);
      cursorY = topY;
    }
  };

  const pushRect = (x: number, y: number, w: number, h: number, rgb: RgbColor) => {
    pages[pages.length - 1].push(
      `${rgbFillCmd(rgb)} ${x.toFixed(2)} ${y.toFixed(2)} ${w.toFixed(2)} ${h.toFixed(2)} re f`,
    );
  };

  const pushRule = (x1: number, x2: number, y: number, width: number, rgb: RgbColor) => {
    pages[pages.length - 1].push(
      `${width.toFixed(2)} w ${rgbStrokeCmd(rgb)} ${x1.toFixed(2)} ${y.toFixed(2)} m ${x2.toFixed(2)} ${y.toFixed(2)} l S`,
    );
  };

  const pushRunsLine = (
    x: number,
    y: number,
    runs: StyledTextRun[],
    size: number,
    rgb: RgbColor = inkDark,
  ) => {
    let curX = x;
    const cmds: string[] = [];
    for (const run of runs) {
      if (run.text === HFILL_MARKER) continue;
      const font = fontIdForStyle(run.style);
      const effSize = size * (run.fontSizeScale ?? 1);
      const runColor = run.color ?? (run.href ? accentRgb : rgb);
      const runWidth = measureTextWidth(run.text, run.style, effSize);
      cmds.push(rgbFillCmd(runColor));
      cmds.push(
        `BT /${font} ${effSize.toFixed(2)} Tf 1 0 0 1 ${curX.toFixed(2)} ${y.toFixed(2)} Tm ${encodePdfWinAnsiLiteral(run.text)} Tj ET`,
      );
      if (run.href && runWidth > 0) {
        pageAnnots[pages.length - 1].push({
          x1: curX,
          y1: y - effSize * 0.22,
          x2: curX + runWidth,
          y2: y + effSize * 0.88,
          uri: run.href,
        });
        cmds.push(
          `0.45 w ${rgbStrokeCmd(runColor)} ${curX.toFixed(2)} ${(y - 1.3).toFixed(2)} m ${(curX + runWidth).toFixed(2)} ${(y - 1.3).toFixed(2)} l S`,
        );
      }
      curX += runWidth;
    }
    if (cmds.length > 0) {
      pages[pages.length - 1].push(cmds.join("\n"));
    }
  };

  const pushRunsWithOptionalHfill = (
    x: number,
    rightX: number,
    y: number,
    runs: StyledTextRun[],
    size: number,
    rgb: RgbColor = inkDark,
    centered = false,
  ) => {
    const hfillIdx = runs.findIndex((r) => r.text === HFILL_MARKER);
    if (hfillIdx !== -1 && !centered) {
      const leftRuns = runs.slice(0, hfillIdx);
      const rightRuns = runs.slice(hfillIdx + 1);
      if (leftRuns.length > 0) {
        pushRunsLine(x, y, leftRuns, size, rgb);
      }
      if (rightRuns.length > 0) {
        const rw = measureRunsWidth(rightRuns, size);
        pushRunsLine(Math.max(x, rightX - rw), y, rightRuns, size, rgb);
      }
      return;
    }
    if (centered) {
      const w = measureRunsWidth(runs, size);
      pushRunsLine(pageWidth / 2 - w / 2, y, runs, size, rgb);
      return;
    }
    pushRunsLine(x, y, runs, size, rgb);
  };

  const lineMaxScale = (line: StyledTextRun[]): number =>
    line.reduce((acc, r) => Math.max(acc, r.fontSizeScale ?? 1), 1);

  const parseInline = (text: string, style: InlineTextStyle = "regular"): StyledTextRun[] =>
    parseInlineLatexRuns(text, style, { colorPalette });

  const pushCenteredRuns = (
    centerX: number,
    y: number,
    runs: StyledTextRun[],
    size: number,
    rgb: RgbColor = inkDark,
  ) => {
    const w = measureRunsWidth(runs, size);
    pushRunsLine(centerX - w / 2, y, runs, size, rgb);
  };

  const pushRightRuns = (
    rightX: number,
    y: number,
    runs: StyledTextRun[],
    size: number,
    rgb: RgbColor = inkDark,
  ) => {
    const w = measureRunsWidth(runs, size);
    pushRunsLine(rightX - w, y, runs, size, rgb);
  };

  const twoColLeftW = isModernCv && cvStyle !== "banking" ? 102 : 0;
  const twoColGap = isModernCv && cvStyle !== "banking" ? 14 : 0;
  const twoColRightX = marginX + twoColLeftW + twoColGap;
  const twoColRightW = contentWidth - twoColLeftW - twoColGap;

  for (const block of blocks) {
    if (block.kind === "cv_header") {
      const m = block.metadata;
      const contactParts = [
        ...m.phones,
        m.email ?? "",
        m.homepage ?? "",
        ...m.socials.map(formatSocialDisplay),
        m.extrainfo ?? "",
      ].filter(Boolean);

      if (m.cvStyle === "classic") {
        ensureSpace(72);
        const startY = cursorY;
        let leftY = startY;
        if (m.name) {
          for (const line of wrapStyledRuns([{ text: m.name, style: "regular" }], contentWidth * 0.58, 20)) {
            pushRunsLine(marginX, leftY, line, 20, inkHeading);
            leftY -= 23;
          }
        }
        if (m.title) {
          for (const line of wrapStyledRuns([{ text: m.title, style: "italic" }], contentWidth * 0.58, 12)) {
            pushRunsLine(marginX, leftY, line, 12, accentRgb);
            leftY -= 15;
          }
        }
        let rightY = startY;
        const rightLines: string[] = [];
        if (m.address) rightLines.push(m.address);
        for (const p of m.phones) rightLines.push(p);
        if (m.email) rightLines.push(m.email);
        if (m.homepage) rightLines.push(m.homepage);
        for (const s of m.socials) rightLines.push(formatSocialDisplay(s));
        for (const rl of rightLines) {
          pushRightRuns(pageWidth - marginX, rightY, [{ text: rl, style: "regular" }], 9, inkMuted);
          rightY -= 12;
        }
        cursorY = Math.min(leftY, rightY) - 10;
      } else if (m.cvStyle === "casual") {
        ensureSpace(64);
        if (m.name) {
          pushRightRuns(pageWidth - marginX, cursorY, [{ text: m.name, style: "regular" }], 22, inkMuted);
          cursorY -= 16;
        }
        pushRule(marginX, pageWidth - marginX, cursorY, 1.4, accentRgb);
        cursorY -= 14;
        if (m.title) {
          pushRightRuns(pageWidth - marginX, cursorY, [{ text: m.title, style: "italic" }], 11, accentRgb);
          cursorY -= 14;
        }
        const casualMeta = [m.address ?? "", ...contactParts].filter(Boolean).join("  •  ");
        if (casualMeta) {
          for (const line of wrapStyledRuns([{ text: casualMeta, style: "regular" }], contentWidth, 9)) {
            pushCenteredRuns(pageWidth / 2, cursorY, line, 9, inkMuted);
            cursorY -= 12;
          }
        }
        cursorY -= 6;
      } else {
        // banking style (default)
        ensureSpace(70);
        const headerRuns: StyledTextRun[] = [];
        if (m.name) {
          headerRuns.push({ text: m.name, style: "regular" });
        }
        if (m.name && m.title) {
          headerRuns.push({ text: "  |  ", style: "regular" });
        }
        if (m.title) {
          headerRuns.push({ text: m.title, style: "regular" });
        }
        const titleLines = wrapStyledRuns(headerRuns, contentWidth, 18);
        for (const line of titleLines) {
          pushCenteredRuns(pageWidth / 2, cursorY, line, 18, inkHeading);
          cursorY -= 21;
        }
        if (m.address) {
          cursorY -= 1;
          for (const line of wrapStyledRuns([{ text: m.address, style: "italic" }], contentWidth, 9.5)) {
            pushCenteredRuns(pageWidth / 2, cursorY, line, 9.5, inkMuted);
            cursorY -= 12.5;
          }
        }
        if (contactParts.length > 0) {
          const contactStr = contactParts.join("   •   ");
          for (const line of wrapStyledRuns([{ text: contactStr, style: "regular" }], contentWidth, 9.5)) {
            pushCenteredRuns(pageWidth / 2, cursorY, line, 9.5, inkDark);
            cursorY -= 13;
          }
        }
        cursorY -= 8;
      }
      continue;
    }

    if (block.kind === "title") {
      ensureSpace(44);
      for (const line of wrapStyledRuns([{ text: block.title, style: "bold" }], contentWidth, 17)) {
        pushRunsLine(marginX, cursorY, line, 17, inkDark);
        cursorY -= 21;
      }
      const meta = [block.author, block.date].filter(Boolean).join(" · ");
      if (meta) {
        pushRunsLine(marginX, cursorY, [{ text: meta, style: "regular" }], 10, inkMuted);
        cursorY -= 15;
      }
      cursorY -= 6;
      continue;
    }

    if (block.kind === "section") {
      const isMain = block.level === 1;
      const size = isMain ? (isCompactCv ? 10.5 : 12) : (isCompactCv ? 9.5 : 10.5);
      const gap = isMain ? (isCompactCv ? 13 : 16) : (isCompactCv ? 11.5 : 14);
      const secText = isMain && cvMeta.uppercaseSections ? block.text.toUpperCase() : block.text;
      ensureSpace(gap + 10);
      cursorY -= isMain ? (isCompactCv ? 5 : 8) : (isCompactCv ? 2.5 : 4);

      if (isModernCv && cvStyle !== "banking" && isMain) {
        pushRect(marginX + twoColLeftW - 34, cursorY + 1, 34, 8.5, accentRgb);
        for (const line of wrapStyledRuns([{ text: secText, style: "bold" }], twoColRightW, size)) {
          pushRunsLine(twoColRightX, cursorY, line, size, accentRgb);
          cursorY -= gap;
        }
        cursorY -= 2;
      } else {
        const secColor = isModernCv || hasCustomPrimary ? accentRgb : inkDark;
        for (const line of wrapStyledRuns([{ text: secText, style: "bold" }], contentWidth, size)) {
          pushRunsLine(marginX, cursorY, line, size, secColor);
          cursorY -= gap;
        }
        if (isMain) {
          pushRule(
            marginX,
            pageWidth - marginX,
            cursorY + (isCompactCv ? 8 : 9),
            0.75,
            isModernCv || hasCustomPrimary ? accentRgb : inkHeading,
          );
          cursorY -= isCompactCv ? 2.5 : 4;
        }
      }
      continue;
    }

    if (block.kind === "cv_item") {
      const fontSize = 9.8;
      const lineGap = 13.5;
      if (isModernCv && cvStyle !== "banking") {
        const labelLines = block.label
          ? wrapStyledRuns([{ text: block.label, style: "regular" }], twoColLeftW, fontSize)
          : [];
        const valLines = wrapStyledRuns(parseInlineLatexRuns(block.value), twoColRightW, fontSize);
        const extraLines = block.extra
          ? wrapStyledRuns(parseInlineLatexRuns(block.extra), twoColRightW, fontSize)
          : [];
        const totalLines = Math.max(labelLines.length, valLines.length + extraLines.length, 1);
        ensureSpace(totalLines * lineGap + 4);
        const startY = cursorY;
        for (let idx = 0; idx < labelLines.length; idx++) {
          pushRightRuns(marginX + twoColLeftW, startY - idx * lineGap, labelLines[idx], fontSize, inkHeading);
        }
        let rIdx = 0;
        for (const vl of valLines) {
          pushRunsLine(twoColRightX, startY - rIdx * lineGap, vl, fontSize, inkDark);
          rIdx++;
        }
        for (const el of extraLines) {
          pushRunsLine(twoColRightX, startY - rIdx * lineGap, el, fontSize, inkMuted);
          rIdx++;
        }
        cursorY = startY - totalLines * lineGap - 3;
      } else {
        const combinedRuns: StyledTextRun[] = [];
        if (block.label) {
          combinedRuns.push({ text: `${block.label}: `, style: "bold" });
        }
        combinedRuns.push(...parseInlineLatexRuns(block.value));
        const mainLines = wrapStyledRuns(combinedRuns, contentWidth, fontSize);
        const extraLines = block.extra
          ? wrapStyledRuns(parseInlineLatexRuns(block.extra), contentWidth, fontSize)
          : [];
        ensureSpace((mainLines.length + extraLines.length) * lineGap + 4);
        for (const line of mainLines) {
          pushRunsLine(marginX, cursorY, line, fontSize, inkDark);
          cursorY -= lineGap;
        }
        for (const el of extraLines) {
          pushRunsLine(marginX, cursorY, el, fontSize, inkMuted);
          cursorY -= lineGap;
        }
        cursorY -= 3;
      }
      continue;
    }

    if (block.kind === "cv_entry") {
      const fontSize = 9.8;
      const lineGap = 13.5;
      const headerRuns: StyledTextRun[] = [];
      if (block.title) {
        headerRuns.push(...parseInlineLatexRuns(block.title, "bold"));
      }
      if (block.institution) {
        if (headerRuns.length > 0) headerRuns.push({ text: ", ", style: "regular" });
        headerRuns.push(...parseInlineLatexRuns(block.institution, "italic"));
      }
      if (block.city) {
        headerRuns.push({ text: `, ${block.city}`, style: "regular" });
      }
      if (block.grade) {
        headerRuns.push({ text: ` (${block.grade})`, style: "regular" });
      }

      if (isModernCv && cvStyle !== "banking") {
        const yearLines = block.years
          ? wrapStyledRuns([{ text: block.years, style: "regular" }], twoColLeftW, fontSize)
          : [];
        const bodyLines = wrapStyledRuns(headerRuns, twoColRightW, fontSize);
        const descLines = block.description
          ? wrapStyledRuns(parseInlineLatexRuns(block.description), twoColRightW, fontSize)
          : [];
        const totalLines = Math.max(yearLines.length, bodyLines.length + descLines.length, 1);
        ensureSpace(totalLines * lineGap + 4);
        const startY = cursorY;
        for (let idx = 0; idx < yearLines.length; idx++) {
          pushRightRuns(marginX + twoColLeftW, startY - idx * lineGap, yearLines[idx], fontSize, inkHeading);
        }
        let rIdx = 0;
        for (const bl of bodyLines) {
          pushRunsLine(twoColRightX, startY - rIdx * lineGap, bl, fontSize, inkDark);
          rIdx++;
        }
        for (const dl of descLines) {
          pushRunsLine(twoColRightX, startY - rIdx * lineGap, dl, fontSize, inkDark);
          rIdx++;
        }
        cursorY = startY - totalLines * lineGap - 4;
      } else {
        const prefixRuns: StyledTextRun[] = [];
        if (block.years) {
          prefixRuns.push({ text: `${block.years}: `, style: "bold" });
        }
        prefixRuns.push(...headerRuns);
        const mainLines = wrapStyledRuns(prefixRuns, contentWidth, fontSize);
        const descLines = block.description
          ? wrapStyledRuns(parseInlineLatexRuns(block.description), contentWidth, fontSize)
          : [];
        ensureSpace((mainLines.length + descLines.length) * lineGap + 4);
        for (const line of mainLines) {
          pushRunsLine(marginX, cursorY, line, fontSize, inkDark);
          cursorY -= lineGap;
        }
        for (const line of descLines) {
          pushRunsLine(marginX, cursorY, line, fontSize, inkDark);
          cursorY -= lineGap;
        }
        cursorY -= 4;
      }
      continue;
    }

    if (block.kind === "cv_double_item") {
      const fontSize = 9.8;
      const lineGap = 13.5;
      const colW = (contentWidth - 16) / 2;
      const leftRuns: StyledTextRun[] = [
        ...(block.leftLabel ? [{ text: `${block.leftLabel}: `, style: "bold" as const }] : []),
        ...parseInlineLatexRuns(block.leftValue),
      ];
      const rightRuns: StyledTextRun[] = [
        ...(block.rightLabel ? [{ text: `${block.rightLabel}: `, style: "bold" as const }] : []),
        ...parseInlineLatexRuns(block.rightValue),
      ];
      const leftLines = wrapStyledRuns(leftRuns, colW, fontSize);
      const rightLines = wrapStyledRuns(rightRuns, colW, fontSize);
      const maxLines = Math.max(leftLines.length, rightLines.length, 1);
      ensureSpace(maxLines * lineGap + 4);
      const startY = cursorY;
      for (let idx = 0; idx < leftLines.length; idx++) {
        pushRunsLine(marginX, startY - idx * lineGap, leftLines[idx], fontSize, inkDark);
      }
      for (let idx = 0; idx < rightLines.length; idx++) {
        pushRunsLine(marginX + colW + 16, startY - idx * lineGap, rightLines[idx], fontSize, inkDark);
      }
      cursorY = startY - maxLines * lineGap - 3;
      continue;
    }

    if (block.kind === "rule") {
      ensureSpace(14);
      pushRule(marginX, pageWidth - marginX, cursorY, 0.6, inkMuted);
      cursorY -= 12;
      continue;
    }

    if (block.kind === "list_item") {
      const fontSize = isCompactCv ? 9.0 : 10;
      const lineGap = isCompactCv ? 11.8 : 13.5;
      const baseX = isModernCv && cvStyle !== "banking" ? twoColRightX : marginX + (isCompactCv ? 8 : 10);
      const maxW = isModernCv && cvStyle !== "banking" ? twoColRightW - 10 : contentWidth - (isCompactCv ? 12 : 16);
      const runs: StyledTextRun[] = [
        { text: "• ", style: "bold", color: hasCustomPrimary ? accentRgb : undefined },
        ...parseInline(block.text),
      ];
      const wrapped = wrapStyledRuns(runs, maxW, fontSize);
      ensureSpace(wrapped.length * lineGap + 2);
      for (let idx = 0; idx < wrapped.length; idx++) {
        pushRunsWithOptionalHfill(
          idx === 0 ? baseX : baseX + 8,
          pageWidth - marginX,
          cursorY,
          wrapped[idx],
          fontSize,
          inkDark,
        );
        cursorY -= lineGap;
      }
      continue;
    }

    // paragraph
    const fontSize = isCompactCv ? 9.1 : 10;
    const baseLineGap = isCompactCv ? 12.0 : 14;
    const baseX = isModernCv && cvStyle !== "banking" ? twoColRightX : marginX;
    const maxW = isModernCv && cvStyle !== "banking" ? twoColRightW : contentWidth;
    const wrapped = wrapStyledRuns(parseInline(block.text), maxW, fontSize);
    const totalNeeded = wrapped.reduce(
      (sum, line) => sum + baseLineGap * Math.max(1, lineMaxScale(line) * 0.92),
      4,
    );
    ensureSpace(totalNeeded);
    for (const line of wrapped) {
      const scale = lineMaxScale(line);
      const stepY = baseLineGap * Math.max(1, scale * 0.92);
      pushRunsWithOptionalHfill(
        baseX,
        pageWidth - marginX,
        cursorY,
        line,
        fontSize,
        inkDark,
        Boolean(block.centered),
      );
      cursorY -= stepY;
    }
    cursorY -= isCompactCv ? 2.5 : 4;
  }

  if (pages[0].length === 0) {
    pushRunsLine(marginX, cursorY, [{ text: "LaTeX Document", style: "regular" }], 11, inkDark);
  }

  // Assemble PDF objects:
  // 1: Catalog, 2: Pages, 3: F1 Helvetica, 4: F2 Helvetica-Bold,
  // 5: F3 Helvetica-Oblique, 6: F4 Helvetica-BoldOblique, 7: F5 Courier,
  // then per-page (Page + Content + Link Annot objects) starting at object 8.
  const encoder = new TextEncoder();
  const objects: string[] = [];
  const pageObjectIds: number[] = [];
  const pageLayouts: Array<{
    pageObjId: number;
    contentObjId: number;
    annotObjIds: number[];
    annots: PdfLinkAnnotation[];
  }> = [];

  let nextObjId = 8;
  for (let p = 0; p < pages.length; p++) {
    const pageObjId = nextObjId++;
    const contentObjId = nextObjId++;
    const annots = pageAnnots[p] ?? [];
    const annotObjIds = annots.map(() => nextObjId++);
    pageObjectIds.push(pageObjId);
    pageLayouts.push({ pageObjId, contentObjId, annotObjIds, annots });
  }

  objects.push("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");
  objects.push(
    `2 0 obj\n<< /Type /Pages /Kids [${pageObjectIds.map((id) => `${id} 0 R`).join(" ")}] /Count ${pageObjectIds.length} >>\nendobj\n`,
  );
  objects.push(
    "3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\nendobj\n",
  );
  objects.push(
    "4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>\nendobj\n",
  );
  objects.push(
    "5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Oblique /Encoding /WinAnsiEncoding >>\nendobj\n",
  );
  objects.push(
    "6 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-BoldOblique /Encoding /WinAnsiEncoding >>\nendobj\n",
  );
  objects.push(
    "7 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Courier /Encoding /WinAnsiEncoding >>\nendobj\n",
  );

  for (let p = 0; p < pages.length; p++) {
    const { pageObjId, contentObjId, annotObjIds, annots } = pageLayouts[p];
    const streamData = pages[p].join("\n");
    const streamLen = encoder.encode(streamData).length;
    const annotsEntry =
      annotObjIds.length > 0
        ? ` /Annots [${annotObjIds.map((id) => `${id} 0 R`).join(" ")}]`
        : "";
    objects.push(
      `${pageObjId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pageWidth} ${pageHeight}] /Resources << /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R /F5 7 0 R >> >> /Contents ${contentObjId} 0 R${annotsEntry} >>\nendobj\n`,
    );
    objects.push(
      `${contentObjId} 0 obj\n<< /Length ${streamLen} >>\nstream\n${streamData}\nendstream\nendobj\n`,
    );
    for (let a = 0; a < annots.length; a++) {
      const annot = annots[a];
      const annotId = annotObjIds[a];
      objects.push(
        `${annotId} 0 obj\n<< /Type /Annot /Subtype /Link /Rect [${annot.x1.toFixed(2)} ${annot.y1.toFixed(2)} ${annot.x2.toFixed(2)} ${annot.y2.toFixed(2)}] /Border [0 0 0] /A << /Type /Action /S /URI /URI ${encodePdfUriLiteral(annot.uri)} >> >>\nendobj\n`,
      );
    }
  }

  const header = "%PDF-1.4\n";
  const chunks: Uint8Array[] = [encoder.encode(header)];
  const offsets: number[] = [0];
  let byteOffset = chunks[0].length;

  for (const objStr of objects) {
    offsets.push(byteOffset);
    const bytes = encoder.encode(objStr);
    chunks.push(bytes);
    byteOffset += bytes.length;
  }

  const xrefStart = byteOffset;
  const xrefLines = [
    `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`,
    ...offsets
      .slice(1)
      .map((off) => `${String(off).padStart(10, "0")} 00000 n \n`),
  ];
  const trailer =
    `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xrefStart}\n%%EOF\n`;

  chunks.push(encoder.encode(xrefLines.join("") + trailer));

  const totalLen = chunks.reduce((acc, arr) => acc + arr.length, 0);
  const result = new Uint8Array(totalLen);
  let pos = 0;
  for (const chunk of chunks) {
    result.set(chunk, pos);
    pos += chunk.length;
  }
  return result;
}

interface SwiftLatexEngineInstance {
  loadEngine?: () => Promise<void>;
  writeMemFSFile?: (filename: string, content: string | Uint8Array) => void;
  setEngineMainFile?: (filename: string) => void;
  compileLaTeX?: () => Promise<{ pdf?: Uint8Array; status?: number }>;
}

function loadScriptOnce(src: string, timeoutMs: number): Promise<void> {
  if (typeof document === "undefined") {
    return Promise.reject(new Error("DOM unavailable"));
  }
  return new Promise((resolve, reject) => {
    const existing = document.querySelector(`script[data-awb-latex-src="${src}"]`);
    if (existing) {
      resolve();
      return;
    }
    const timer = window.setTimeout(() => {
      reject(new Error("Timed out loading LaTeX WASM engine."));
    }, timeoutMs);

    const script = document.createElement("script");
    script.src = src;
    script.async = true;
    script.setAttribute("data-awb-latex-src", src);
    script.onload = () => {
      window.clearTimeout(timer);
      resolve();
    };
    script.onerror = () => {
      window.clearTimeout(timer);
      reject(new Error("Failed to load LaTeX WASM script."));
    };
    document.head.appendChild(script);
  });
}

async function tryCompileWithWasm(
  texSource: string,
  wasmEngineUrl: string,
  timeoutMs: number,
): Promise<Uint8Array | null> {
  if (typeof window === "undefined") return null;
  await loadScriptOnce(wasmEngineUrl, timeoutMs);
  const win = window as unknown as {
    PdfTeXEngine?: new () => SwiftLatexEngineInstance;
  };
  if (typeof win.PdfTeXEngine !== "function") {
    return null;
  }
  const engine = new win.PdfTeXEngine();
  if (engine.loadEngine) {
    await Promise.race([
      engine.loadEngine(),
      new Promise<never>((_, reject) =>
        window.setTimeout(
          () => reject(new Error("WASM engine init timeout")),
          timeoutMs,
        ),
      ),
    ]);
  }
  engine.writeMemFSFile?.("main.tex", texSource);
  engine.setEngineMainFile?.("main.tex");
  const compiled = await engine.compileLaTeX?.();
  if (
    compiled?.pdf &&
    compiled.pdf.length > 8 &&
    compiled.pdf[0] === 0x25 &&
    compiled.pdf[1] === 0x50
  ) {
    return compiled.pdf;
  }
  return null;
}

/**
 * Compile validated LaTeX source to PDF in the browser:
 * uses an explicit custom WASM PdfTeX URL when provided, otherwise runs the
 * instant local TypeScript PDF 1.4 renderer with `moderncv` & `article` support.
 */
export async function compileLatexToPdf(
  texSource: string,
  options?: { wasmEngineUrl?: string; timeoutMs?: number },
): Promise<{
  pdfBytes: Uint8Array;
  engine: "wasm_pdftex" | "browser_pdf_fallback";
  warnings: string[];
}> {
  const safety = validateClientLatexSafety(texSource);
  if (!safety.safe) {
    throw new Error(safety.errors.join(" "));
  }

  const timeoutMs = options?.timeoutMs ?? 10000;
  const winOverride =
    typeof window !== "undefined"
      ? (window as unknown as { __AWB_LATEX_WASM_URL__?: string })
          .__AWB_LATEX_WASM_URL__
      : undefined;
  const wasmUrl = options?.wasmEngineUrl ?? winOverride;
  const warnings: string[] = [];

  if (typeof window !== "undefined" && wasmUrl) {
    try {
      const wasmPdf = await tryCompileWithWasm(texSource, wasmUrl, timeoutMs);
      if (wasmPdf) {
        return {
          pdfBytes: wasmPdf,
          engine: "wasm_pdftex",
          warnings,
        };
      }
    } catch (err) {
      warnings.push(
        err instanceof Error
          ? err.message
          : "WASM compiler unavailable; used local PDF renderer.",
      );
    }
  }

  return {
    pdfBytes: compileLatexToPdfFallback(texSource),
    engine: "browser_pdf_fallback",
    warnings,
  };
}
