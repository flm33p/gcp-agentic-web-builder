export interface LatexSafetyReport {
  safe: boolean;
  errors: string[];
}

export type LatexDocBlock =
  | { kind: "title"; title: string; author?: string; date?: string }
  | { kind: "section"; level: 1 | 2; text: string }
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

export function looksLikeLatexDocument(text: string | null | undefined): boolean {
  const trimmed = (text ?? "").trim();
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

function unescapeLatexText(raw: string): string {
  let out = raw;
  out = out.replace(/\\href\{([^}]*)\}\{([^}]*)\}/g, "$2 ($1)");
  out = out.replace(/\\textbf\{([^}]*)\}/g, "$1");
  out = out.replace(/\\textit\{([^}]*)\}/g, "$1");
  out = out.replace(/\\emph\{([^}]*)\}/g, "$1");
  out = out.replace(/\\texttt\{([^}]*)\}/g, "$1");
  out = out.replace(/\\underline\{([^}]*)\}/g, "$1");
  out = out.replace(/\\large\b|\\Large\b|\\LARGE\b|\\small\b|\\bfseries\b|\\itshape\b/g, "");
  out = out.replace(/\\%/g, "%");
  out = out.replace(/\\&/g, "&");
  out = out.replace(/\\_/g, "_");
  out = out.replace(/\\\$/g, "$");
  out = out.replace(/\\#/g, "#");
  out = out.replace(/\\textbullet\b/g, "•");
  out = out.replace(/--/g, "-");
  out = out.replace(/\\\\/g, "\n");
  out = out.replace(/\\[a-zA-Z]+\*?(?:\[[^\]]*\])?/g, " ");
  out = out.replace(/[{}]/g, "");
  return out.replace(/[ \t]+/g, " ").trim();
}

export function parseLatexToDocumentBlocks(texSource: string): LatexDocBlock[] {
  const blocks: LatexDocBlock[] = [];
  const titleMatch = /\\title\{([^}]*)\}/.exec(texSource);
  const authorMatch = /\\author\{([^}]*)\}/.exec(texSource);
  const dateMatch = /\\date\{([^}]*)\}/.exec(texSource);

  if (titleMatch) {
    blocks.push({
      kind: "title",
      title: unescapeLatexText(titleMatch[1]),
      author: authorMatch ? unescapeLatexText(authorMatch[1]) : undefined,
      date: dateMatch ? unescapeLatexText(dateMatch[1]) : undefined,
    });
  }

  const beginIdx = texSource.indexOf("\\begin{document}");
  const endIdx = texSource.indexOf("\\end{document}");
  const body =
    beginIdx !== -1 && endIdx > beginIdx
      ? texSource.slice(beginIdx + "\\begin{document}".length, endIdx)
      : texSource;

  const cleanLines = body
    .replace(/\r\n/g, "\n")
    .split("\n")
    .map((line) => line.replace(/(?<!\\)%.*$/, "").trim());

  let paraBuffer: string[] = [];
  const flushPara = () => {
    if (paraBuffer.length === 0) return;
    const text = unescapeLatexText(paraBuffer.join(" "));
    if (text) {
      blocks.push({ kind: "paragraph", text });
    }
    paraBuffer = [];
  };

  for (const line of cleanLines) {
    if (!line) {
      flushPara();
      continue;
    }
    if (
      line === "\\maketitle" ||
      line.startsWith("\\begin{itemize") ||
      line.startsWith("\\end{itemize") ||
      line.startsWith("\\begin{enumerate") ||
      line.startsWith("\\end{enumerate") ||
      line.startsWith("\\vspace")
    ) {
      flushPara();
      continue;
    }
    if (line.startsWith("\\hrule") || line.startsWith("\\noindent\\rule")) {
      flushPara();
      blocks.push({ kind: "rule" });
      continue;
    }
    const secMatch = /^\\section\*?\{([^}]*)\}/.exec(line);
    if (secMatch) {
      flushPara();
      blocks.push({ kind: "section", level: 1, text: unescapeLatexText(secMatch[1]) });
      continue;
    }
    const subMatch = /^\\subsection\*?\{([^}]*)\}/.exec(line);
    if (subMatch) {
      flushPara();
      blocks.push({ kind: "section", level: 2, text: unescapeLatexText(subMatch[1]) });
      continue;
    }
    if (line.startsWith("\\item")) {
      flushPara();
      const itemText = unescapeLatexText(line.replace(/^\\item\s*/, ""));
      if (itemText) {
        blocks.push({ kind: "list_item", text: itemText });
      }
      continue;
    }
    paraBuffer.push(line);
  }
  flushPara();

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

function wrapLine(text: string, maxChars: number): string[] {
  const words = text.split(/\s+/).filter(Boolean);
  if (words.length === 0) return [];
  const lines: string[] = [];
  let current = words[0];
  for (let i = 1; i < words.length; i++) {
    if (current.length + 1 + words[i].length <= maxChars) {
      current += ` ${words[i]}`;
    } else {
      lines.push(current);
      current = words[i];
    }
  }
  lines.push(current);
  return lines;
}

/**
 * Deterministic pure-TypeScript PDF 1.4 compiler used as an instant browser fallback
 * when external SwiftLaTeX / BusyTeX WASM assets are unavailable or blocked.
 */
export function compileLatexToPdfFallback(texSource: string): Uint8Array {
  const blocks = parseLatexToDocumentBlocks(texSource);
  const pageWidth = 595;
  const pageHeight = 842;
  const marginX = 52;
  const minY = 56;

  const pages: string[][] = [[]];
  let cursorY = pageHeight - 58;

  const ensureSpace = (needed: number) => {
    if (cursorY - needed < minY) {
      pages.push([]);
      cursorY = pageHeight - 58;
    }
  };

  const pushTextLine = (
    font: "F1" | "F2",
    size: number,
    x: number,
    y: number,
    text: string,
  ) => {
    pages[pages.length - 1].push(
      `BT /${font} ${size} Tf 1 0 0 1 ${x} ${y} Tm ${encodePdfWinAnsiLiteral(text)} Tj ET`,
    );
  };

  for (const block of blocks) {
    if (block.kind === "title") {
      ensureSpace(44);
      for (const line of wrapLine(block.title, 62)) {
        pushTextLine("F2", 18, marginX, cursorY, line);
        cursorY -= 22;
      }
      const meta = [block.author, block.date].filter(Boolean).join(" · ");
      if (meta) {
        pushTextLine("F1", 10, marginX, cursorY, meta);
        cursorY -= 16;
      }
      cursorY -= 8;
      continue;
    }

    if (block.kind === "section") {
      const size = block.level === 1 ? 13 : 11;
      const lineGap = block.level === 1 ? 18 : 15;
      ensureSpace(lineGap + 10);
      cursorY -= 6;
      for (const line of wrapLine(block.text, 78)) {
        pushTextLine("F2", size, marginX, cursorY, line);
        cursorY -= lineGap;
      }
      if (block.level === 1) {
        pages[pages.length - 1].push(
          `0.6 w ${marginX} ${cursorY + 6} m ${pageWidth - marginX} ${cursorY + 6} l S`,
        );
        cursorY -= 4;
      }
      continue;
    }

    if (block.kind === "rule") {
      ensureSpace(14);
      pages[pages.length - 1].push(
        `0.6 w ${marginX} ${cursorY} m ${pageWidth - marginX} ${cursorY} l S`,
      );
      cursorY -= 12;
      continue;
    }

    if (block.kind === "list_item") {
      const wrapped = wrapLine(`• ${block.text}`, 86);
      for (let idx = 0; idx < wrapped.length; idx++) {
        ensureSpace(14);
        pushTextLine(
          "F1",
          10.5,
          idx === 0 ? marginX + 10 : marginX + 18,
          cursorY,
          wrapped[idx],
        );
        cursorY -= 14;
      }
      continue;
    }

    const wrapped = wrapLine(block.text, 88);
    for (const line of wrapped) {
      ensureSpace(14);
      pushTextLine("F1", 10.5, marginX, cursorY, line);
      cursorY -= 14;
    }
    cursorY -= 4;
  }

  if (pages[0].length === 0) {
    pushTextLine("F1", 11, marginX, cursorY, "LaTeX Document");
  }

  // Assemble PDF objects:
  // 1: Catalog, 2: Pages, 3: F1 Helvetica, 4: F2 Helvetica-Bold, then (Page + Content) pairs
  const encoder = new TextEncoder();
  const objects: string[] = [];
  const pageObjectIds: number[] = [];

  for (let p = 0; p < pages.length; p++) {
    const pageObjId = 5 + p * 2;
    pageObjectIds.push(pageObjId);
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

  for (let p = 0; p < pages.length; p++) {
    const pageObjId = 5 + p * 2;
    const contentObjId = pageObjId + 1;
    const streamData = pages[p].join("\n");
    const streamLen = encoder.encode(streamData).length;
    objects.push(
      `${pageObjId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pageWidth} ${pageHeight}] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${contentObjId} 0 R >>\nendobj\n`,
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

const DEFAULT_SWIFTLATEX_URL =
  "https://cdn.jsdelivr.net/npm/swiftlatex@2.0.0/dist/PdfTeXEngine.js";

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
 * attempts lazy-loaded client-side WASM PdfTeX first, falling back seamlessly
 * to the deterministic TypeScript PDF 1.4 generator (0 Cloud Run RAM).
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
  const wasmUrl = options?.wasmEngineUrl ?? winOverride ?? DEFAULT_SWIFTLATEX_URL;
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
