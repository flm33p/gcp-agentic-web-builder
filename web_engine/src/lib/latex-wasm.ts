export interface LatexSafetyReport {
  safe: boolean;
  errors: string[];
}

export type InlineTextStyle = "regular" | "bold" | "italic" | "boldItalic" | "mono";

export interface StyledTextRun {
  text: string;
  style: InlineTextStyle;
}

export type CvLayoutStyle = "banking" | "classic" | "casual";

export interface CvHeaderMetadata {
  docClass: "moderncv" | "article";
  cvStyle: CvLayoutStyle;
  cvColor: string;
  marginX: number;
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
  | { kind: "paragraph"; text: string }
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

function pushRun(runs: StyledTextRun[], text: string, style: InlineTextStyle): void {
  if (!text) return;
  const normalized = text.replace(/[ \t\r\n]+/g, " ");
  if (runs.length > 0 && runs[runs.length - 1].style === style) {
    runs[runs.length - 1].text += normalized;
  } else {
    runs.push({ text: normalized, style });
  }
}

export function parseInlineLatexRuns(
  raw: string,
  baseStyle: InlineTextStyle = "regular",
): StyledTextRun[] {
  const runs: StyledTextRun[] = [];
  const src = raw ?? "";
  let i = 0;

  while (i < src.length) {
    const ch = src[i];
    if (ch === "\\") {
      const next = src[i + 1];
      if (next === "\\") {
        pushRun(runs, "\n", baseStyle);
        i += 2;
        continue;
      }
      if (next === "%" || next === "&" || next === "_" || next === "$" || next === "#" || next === "{" || next === "}") {
        pushRun(runs, next, baseStyle);
        i += 2;
        continue;
      }
      if (next === "~") {
        pushRun(runs, "~", baseStyle);
        i += 2;
        continue;
      }
      if (next === " ") {
        pushRun(runs, " ", baseStyle);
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
            for (const r of parseInlineLatexRuns(arg.value, upgradeStyle(baseStyle, "bold"))) {
              pushRun(runs, r.text, r.style);
            }
            i = arg.nextPos;
            continue;
          }
        }
        if (cmd === "textit" || cmd === "emph" || cmd === "it") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, upgradeStyle(baseStyle, "italic"))) {
              pushRun(runs, r.text, r.style);
            }
            i = arg.nextPos;
            continue;
          }
        }
        if (cmd === "texttt") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, upgradeStyle(baseStyle, "mono"))) {
              pushRun(runs, r.text, r.style);
            }
            i = arg.nextPos;
            continue;
          }
        }
        if (cmd === "underline" || cmd === "mbox" || cmd === "textrm" || cmd === "textsf") {
          const arg = readBracedArg(src, cursor);
          if (arg) {
            for (const r of parseInlineLatexRuns(arg.value, baseStyle)) {
              pushRun(runs, r.text, r.style);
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
              const inner = labelArg.value.trim() ? labelArg.value : urlArg.value;
              for (const r of parseInlineLatexRuns(inner, baseStyle)) {
                pushRun(runs, r.text, r.style);
              }
              i = labelArg.nextPos;
              continue;
            }
          }
        }
        if (cmd === "url") {
          const urlArg = readBracedArg(src, cursor);
          if (urlArg) {
            pushRun(runs, urlArg.value.trim(), baseStyle);
            i = urlArg.nextPos;
            continue;
          }
        }
        if (cmd === "textbullet") {
          pushRun(runs, "•", baseStyle);
          i = cursor;
          continue;
        }
        if (cmd === "newline" || cmd === "par") {
          pushRun(runs, "\n", baseStyle);
          i = cursor;
          continue;
        }
        if (cmd === "textcolor") {
          const opt = readOptionalBracketArg(src, cursor);
          if (opt) cursor = opt.nextPos;
          const colorArg = readBracedArg(src, cursor);
          if (colorArg) {
            const textArg = readBracedArg(src, colorArg.nextPos);
            if (textArg) {
              for (const r of parseInlineLatexRuns(textArg.value, baseStyle)) {
                pushRun(runs, r.text, r.style);
              }
              i = textArg.nextPos;
              continue;
            }
          }
        }
        // Generic unknown formatting macro: skip optional [..] and expand or skip
        const opt = readOptionalBracketArg(src, cursor);
        if (opt) cursor = opt.nextPos;
        const brace = readBracedArg(src, cursor, false);
        if (brace) {
          for (const r of parseInlineLatexRuns(brace.value, baseStyle)) {
            pushRun(runs, r.text, r.style);
          }
          i = brace.nextPos;
          continue;
        }
        // Standalone switch like \small, \bfseries, \newline: skip trailing spaces if at start
        i = cursor;
        continue;
      }
      i++;
      continue;
    }

    if (ch === "{") {
      const group = readBracedArg(src, i);
      if (group) {
        for (const r of parseInlineLatexRuns(group.value, baseStyle)) {
          pushRun(runs, r.text, r.style);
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
      pushRun(runs, " ", baseStyle);
      i++;
      continue;
    }

    if (src.startsWith("---", i)) {
      pushRun(runs, "—", baseStyle);
      i += 3;
      continue;
    }
    if (src.startsWith("--", i)) {
      pushRun(runs, "–", baseStyle);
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
    pushRun(runs, src.slice(i, end), baseStyle);
    i = end;
  }

  // Trim leading/trailing spaces on boundary runs
  if (runs.length > 0) {
    runs[0].text = runs[0].text.replace(/^[ \t]+/, "");
    runs[runs.length - 1].text = runs[runs.length - 1].text.replace(/[ \t]+$/, "");
  }
  return runs.filter((r) => r.text.length > 0);
}

function unescapeLatexText(raw: string): string {
  return parseInlineLatexRuns(raw)
    .map((r) => r.text)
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

  let marginX = 48;
  const geomMatch = /\\usepackage\[([^\]]*scale\s*=\s*([0-9.]+)[^\]]*)\]\{geometry\}/.exec(
    cleanSource,
  );
  if (geomMatch) {
    const scale = Number.parseFloat(geomMatch[2]);
    if (Number.isFinite(scale) && scale >= 0.5 && scale <= 0.96) {
      marginX = Math.max(28, Math.min(68, Math.round((595 * (1 - scale)) / 2)));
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
  const flushPara = () => {
    const trimmed = paraBuffer.trim();
    paraBuffer = "";
    if (!trimmed) return;
    if (unescapeLatexText(trimmed)) {
      blocks.push({ kind: "paragraph", text: trimmed });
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
    total += measureTextWidth(run.text, run.style, fontSize);
  }
  return total;
}

interface StyledToken {
  text: string;
  style: InlineTextStyle;
  isSpace: boolean;
  isNewline: boolean;
}

function tokenizeStyledRuns(runs: StyledTextRun[]): StyledToken[] {
  const tokens: StyledToken[] = [];
  for (const run of runs) {
    const parts = run.text.split(/(\n|[ \t]+)/);
    for (const part of parts) {
      if (!part) continue;
      if (part === "\n") {
        tokens.push({ text: "\n", style: run.style, isSpace: false, isNewline: true });
      } else if (/^[ \t]+$/.test(part)) {
        tokens.push({ text: " ", style: run.style, isSpace: true, isNewline: false });
      } else {
        tokens.push({ text: part, style: run.style, isSpace: false, isNewline: false });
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
      if (lineRuns.length > 0 && lineRuns[lineRuns.length - 1].style === tok.style) {
        lineRuns[lineRuns.length - 1].text += tok.text;
      } else {
        lineRuns.push({ text: tok.text, style: tok.style });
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
    if (tok.isSpace && currentTokens.length === 0) {
      continue;
    }
    const w = measureTextWidth(tok.text, tok.style, fontSize);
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

type RgbColor = [number, number, number];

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
  const blocks = parseLatexToDocumentBlocks(texSource);
  const pageWidth = 595;
  const pageHeight = 842;

  const headerBlock = blocks.find((b) => b.kind === "cv_header") as
    | Extract<LatexDocBlock, { kind: "cv_header" }>
    | undefined;
  const cvMeta = headerBlock?.metadata;
  const isModernCv = cvMeta?.docClass === "moderncv";
  const cvStyle: CvLayoutStyle = cvMeta?.cvStyle ?? "banking";
  const accentRgb = resolveCvAccentRgb(cvMeta?.cvColor);
  const marginX = cvMeta?.marginX ?? 48;
  const contentWidth = pageWidth - marginX * 2;
  const topY = pageHeight - 48;
  const minY = 48;

  const inkDark: RgbColor = [0.11, 0.12, 0.14];
  const inkHeading: RgbColor = [0.16, 0.18, 0.21];
  const inkMuted: RgbColor = [0.38, 0.40, 0.44];

  const pages: string[][] = [[]];
  let cursorY = topY;

  const ensureSpace = (needed: number) => {
    if (cursorY - needed < minY) {
      pages.push([]);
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
    const cmds: string[] = [rgbFillCmd(rgb)];
    for (const run of runs) {
      const font = fontIdForStyle(run.style);
      cmds.push(
        `BT /${font} ${size} Tf 1 0 0 1 ${curX.toFixed(2)} ${y.toFixed(2)} Tm ${encodePdfWinAnsiLiteral(run.text)} Tj ET`,
      );
      curX += measureTextWidth(run.text, run.style, size);
    }
    pages[pages.length - 1].push(cmds.join("\n"));
  };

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
      const size = isMain ? 12 : 10.5;
      const gap = isMain ? 16 : 14;
      ensureSpace(gap + 14);
      cursorY -= isMain ? 8 : 4;

      if (isModernCv && cvStyle !== "banking" && isMain) {
        pushRect(marginX + twoColLeftW - 34, cursorY + 1, 34, 8.5, accentRgb);
        for (const line of wrapStyledRuns([{ text: block.text, style: "bold" }], twoColRightW, size)) {
          pushRunsLine(twoColRightX, cursorY, line, size, accentRgb);
          cursorY -= gap;
        }
        cursorY -= 2;
      } else {
        const secColor = isModernCv ? accentRgb : inkDark;
        for (const line of wrapStyledRuns([{ text: block.text, style: "bold" }], contentWidth, size)) {
          pushRunsLine(marginX, cursorY, line, size, secColor);
          cursorY -= gap;
        }
        if (isMain) {
          pushRule(marginX, pageWidth - marginX, cursorY + 9, 0.75, isModernCv ? accentRgb : inkHeading);
          cursorY -= 4;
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
      const fontSize = 10;
      const lineGap = 13.5;
      const baseX = isModernCv && cvStyle !== "banking" ? twoColRightX : marginX + 10;
      const maxW = isModernCv && cvStyle !== "banking" ? twoColRightW - 10 : contentWidth - 16;
      const runs: StyledTextRun[] = [
        { text: "• ", style: "bold" },
        ...parseInlineLatexRuns(block.text),
      ];
      const wrapped = wrapStyledRuns(runs, maxW, fontSize);
      ensureSpace(wrapped.length * lineGap + 2);
      for (let idx = 0; idx < wrapped.length; idx++) {
        pushRunsLine(idx === 0 ? baseX : baseX + 8, cursorY, wrapped[idx], fontSize, inkDark);
        cursorY -= lineGap;
      }
      continue;
    }

    // paragraph
    const fontSize = 10;
    const lineGap = 14;
    const baseX = isModernCv && cvStyle !== "banking" ? twoColRightX : marginX;
    const maxW = isModernCv && cvStyle !== "banking" ? twoColRightW : contentWidth;
    const wrapped = wrapStyledRuns(parseInlineLatexRuns(block.text), maxW, fontSize);
    ensureSpace(wrapped.length * lineGap + 4);
    for (const line of wrapped) {
      pushRunsLine(baseX, cursorY, line, fontSize, inkDark);
      cursorY -= lineGap;
    }
    cursorY -= 4;
  }

  if (pages[0].length === 0) {
    pushRunsLine(marginX, cursorY, [{ text: "LaTeX Document", style: "regular" }], 11, inkDark);
  }

  // Assemble PDF objects:
  // 1: Catalog, 2: Pages, 3: F1 Helvetica, 4: F2 Helvetica-Bold,
  // 5: F3 Helvetica-Oblique, 6: F4 Helvetica-BoldOblique, 7: F5 Courier,
  // then (Page + Content) pairs starting at object 8.
  const encoder = new TextEncoder();
  const objects: string[] = [];
  const pageObjectIds: number[] = [];

  for (let p = 0; p < pages.length; p++) {
    pageObjectIds.push(8 + p * 2);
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
    const pageObjId = 8 + p * 2;
    const contentObjId = pageObjId + 1;
    const streamData = pages[p].join("\n");
    const streamLen = encoder.encode(streamData).length;
    objects.push(
      `${pageObjId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pageWidth} ${pageHeight}] /Resources << /Font << /F1 3 0 R /F2 4 0 R /F3 5 0 R /F4 6 0 R /F5 7 0 R >> >> /Contents ${contentObjId} 0 R >>\nendobj\n`,
    );
    objects.push(
      `${contentObjId} 0 obj\n<< /Length ${streamLen} >>\nstream\n${streamData}\nendstream\nendobj\n`,
    );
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
