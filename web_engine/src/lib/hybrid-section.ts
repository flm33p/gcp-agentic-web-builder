import type { ComponentSpec, PageSectionSpec } from "../types/openapi.ts";

export interface HybridTextNode {
  kind: "text";
  text: string;
}

export interface HybridElementNode {
  kind: "element";
  tag: string;
  attrs: Record<string, string>;
  children: HybridNode[];
}

export interface HybridSlotNode {
  kind: "slot";
  slotId: string;
  tag: string;
  attrs: Record<string, string>;
}

export type HybridNode = HybridTextNode | HybridElementNode | HybridSlotNode;

const VOID_TAGS = new Set([
  "area",
  "base",
  "br",
  "col",
  "embed",
  "hr",
  "img",
  "input",
  "link",
  "meta",
  "param",
  "source",
  "track",
  "wbr",
]);

const ALLOWED_TAGS = new Set([
  "section",
  "header",
  "footer",
  "main",
  "article",
  "aside",
  "nav",
  "div",
  "span",
  "p",
  "h1",
  "h2",
  "h3",
  "h4",
  "h5",
  "h6",
  "ul",
  "ol",
  "li",
  "dl",
  "dt",
  "dd",
  "a",
  "strong",
  "em",
  "b",
  "i",
  "u",
  "small",
  "mark",
  "code",
  "pre",
  "blockquote",
  "figure",
  "figcaption",
  "img",
  "video",
  "source",
  "picture",
  "hr",
  "br",
  "table",
  "thead",
  "tbody",
  "tr",
  "th",
  "td",
  "svg",
  "path",
  "circle",
  "rect",
  "line",
  "polyline",
  "polygon",
  "g",
  "time",
  "details",
  "summary",
]);

const FORBIDDEN_BLOCK_TAG_RE =
  /<\s*(script|iframe|object|embed|style|link|meta|base)\b[^>]*>[\s\S]*?<\s*\/\s*\1\s*>/gi;
const FORBIDDEN_SELF_TAG_RE =
  /<\s*(script|iframe|object|embed|style|link|meta|base)\b[^>]*\/?>/gi;
const INTERNAL_NOISE_PATTERNS: RegExp[] = [
  /\bzero_tokens_badge\b/gi,
  /\bPlano de Datos Aislado(?:\s*·\s*\$0\/mes)?\b/gi,
  /\bIsolated Data Plane(?:\s*·\s*\$0\/month)?\b/gi,
  /\b0\s+Tokens?\b/gi,
  /\b0\s+Output\s+Tokens?\b/gi,
  /\bfirestore_native\b/gi,
  /\bgemini-4-(?:hydrogen|argon|carbon)\b/gi,
  /\bgemini-decision-1\b/gi,
];

function decodeHtmlEntities(input: string): string {
  return input
    .replaceAll("&amp;", "&")
    .replaceAll("&lt;", "<")
    .replaceAll("&gt;", ">")
    .replaceAll("&quot;", '"')
    .replaceAll("&#39;", "'")
    .replaceAll("&#x27;", "'")
    .replaceAll("&nbsp;", " ");
}

function isSafeUrl(url: string): boolean {
  const trimmed = url.trim();
  if (!trimmed) return false;
  const lowered = trimmed.toLowerCase();
  if (
    lowered.startsWith("javascript:") ||
    lowered.startsWith("vbscript:") ||
    lowered.startsWith("data:text/html")
  ) {
    return false;
  }
  return (
    lowered.startsWith("https://") ||
    lowered.startsWith("http://") ||
    lowered.startsWith("mailto:") ||
    trimmed.startsWith("/") ||
    trimmed.startsWith("#") ||
    lowered.startsWith("data:image/")
  );
}

/**
 * Defense-in-depth sanitizer removing forbidden tags, event handlers, dangerous URLs,
 * and internal backend telemetry noise from hybrid HTML templates.
 */
export function sanitizeHybridHtml(rawHtml: string): string {
  if (!rawHtml) return "";
  let cleaned = rawHtml
    .replace(FORBIDDEN_BLOCK_TAG_RE, "")
    .replace(FORBIDDEN_SELF_TAG_RE, "")
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/\s+on[a-z]{2,24}\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>]+)/gi, "")
    .replace(/\/api\/v1\/sites\//g, "/api/sites/");

  for (const pattern of INTERNAL_NOISE_PATTERNS) {
    cleaned = cleaned.replace(pattern, "");
  }
  return cleaned.trim();
}

/**
 * Parse inline CSS preserving `--refero-*` custom properties and converting
 * standard kebab-case CSS properties to React camelCase style keys.
 */
export function parseInlineStyle(styleAttr: string): Record<string, string> {
  const result: Record<string, string> = {};
  if (!styleAttr) return result;
  for (const decl of styleAttr.split(";")) {
    const colonIdx = decl.indexOf(":");
    if (colonIdx <= 0) continue;
    const rawKey = decl.slice(0, colonIdx).trim();
    const rawVal = decl.slice(colonIdx + 1).trim();
    if (!rawKey || !rawVal) continue;
    const loweredVal = rawVal.toLowerCase();
    if (
      loweredVal.includes("expression(") ||
      loweredVal.includes("javascript:") ||
      loweredVal.includes("vbscript:")
    ) {
      continue;
    }
    if (rawKey.startsWith("--")) {
      result[rawKey] = rawVal;
      continue;
    }
    const camelKey = rawKey
      .toLowerCase()
      .replace(/-([a-z])/g, (_, ch: string) => ch.toUpperCase());
    result[camelKey] = rawVal;
  }
  return result;
}

function parseAttributes(rawAttrStr: string): Record<string, string> {
  const attrs: Record<string, string> = {};
  const attrRegex =
    /([a-zA-Z_:][a-zA-Z0-9_.:-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/g;
  let match: RegExpExecArray | null;
  while ((match = attrRegex.exec(rawAttrStr)) !== null) {
    const name = match[1].toLowerCase();
    if (name.startsWith("on")) continue;
    const value = decodeHtmlEntities(match[2] ?? match[3] ?? match[4] ?? "");
    if ((name === "href" || name === "src" || name === "poster") && !isSafeUrl(value)) {
      continue;
    }
    attrs[name] = value;
  }
  return attrs;
}

/**
 * Parse sanitized HTML into an AST preserving nested layout containers and
 * promoting `[data-awb-slot="..."]` elements to declarative React island mount points.
 */
export function parseHybridHtml(rawHtml: string): HybridNode[] {
  const sanitized = sanitizeHybridHtml(rawHtml);
  if (!sanitized) return [];

  const rootChildren: HybridNode[] = [];
  const stack: Array<{ tag: string; children: HybridNode[] }> = [
    { tag: "__root__", children: rootChildren },
  ];

  const tagRe = /<\/?([a-zA-Z][a-zA-Z0-9-]*)\b([^>]*)>/g;
  let lastIndex = 0;
  let match: RegExpExecArray | null;

  while ((match = tagRe.exec(sanitized)) !== null) {
    if (match.index > lastIndex) {
      const textChunk = decodeHtmlEntities(sanitized.slice(lastIndex, match.index));
      if (textChunk) {
        stack[stack.length - 1].children.push({ kind: "text", text: textChunk });
      }
    }
    lastIndex = tagRe.lastIndex;

    const fullTag = match[0];
    const tagName = match[1].toLowerCase();
    const rawAttrStr = match[2] ?? "";
    const isClosing = fullTag.startsWith("</");
    const isSelfClosing = fullTag.endsWith("/>") || VOID_TAGS.has(tagName);

    if (!ALLOWED_TAGS.has(tagName)) {
      continue;
    }

    if (isClosing) {
      for (let i = stack.length - 1; i >= 1; i--) {
        if (stack[i].tag === tagName) {
          stack.length = i;
          break;
        }
      }
      continue;
    }

    const attrs = parseAttributes(rawAttrStr);
    const slotId = attrs["data-awb-slot"]?.trim();
    if (slotId) {
      const slotNode: HybridSlotNode = {
        kind: "slot",
        slotId,
        tag: tagName,
        attrs,
      };
      stack[stack.length - 1].children.push(slotNode);
      if (!isSelfClosing) {
        // Consume nested placeholder markup inside a slot container without rendering it twice
        stack.push({ tag: tagName, children: [] });
      }
      continue;
    }

    const elemNode: HybridElementNode = {
      kind: "element",
      tag: tagName,
      attrs,
      children: [],
    };
    stack[stack.length - 1].children.push(elemNode);
    if (!isSelfClosing) {
      stack.push({ tag: tagName, children: elemNode.children });
    }
  }

  if (lastIndex < sanitized.length) {
    const trailing = decodeHtmlEntities(sanitized.slice(lastIndex));
    if (trailing) {
      stack[stack.length - 1].children.push({ kind: "text", text: trailing });
    }
  }

  return rootChildren;
}

export function extractSlotIdsFromHtml(rawHtml: string): string[] {
  const nodes = parseHybridHtml(rawHtml);
  const found: string[] = [];
  const seen = new Set<string>();

  const walk = (list: HybridNode[]) => {
    for (const node of list) {
      if (node.kind === "slot") {
        if (!seen.has(node.slotId)) {
          seen.add(node.slotId);
          found.push(node.slotId);
        }
      } else if (node.kind === "element") {
        walk(node.children);
      }
    }
  };

  walk(nodes);
  return found;
}

export function canonicalSlotForComponent(comp: ComponentSpec): string {
  if (comp.sandbox_iframe?.enabled || comp.component_kind === "SandboxHtmlBlock" || comp.component_kind === "SandboxIframeBlock") {
    return "sandbox";
  }
  if (comp.component_kind === "MediaGalleryIsland") {
    return "media";
  }
  if (comp.engine_type === "DATABASE_ONLY" && comp.collection_name) {
    return "catalog";
  }
  if (comp.engine_type === "DECISION_MODEL") {
    return "decision";
  }
  return "rag";
}

export function matchComponentsToSlots(
  section: PageSectionSpec,
  foundSlotIds: string[],
): { bySlot: Record<string, ComponentSpec[]>; unmatched: ComponentSpec[] } {
  const bySlot: Record<string, ComponentSpec[]> = {};
  for (const slotId of foundSlotIds) {
    bySlot[slotId] = [];
  }

  const slotSet = new Set(foundSlotIds);
  const unmatched: ComponentSpec[] = [];

  for (const comp of section.components) {
    const canonical = canonicalSlotForComponent(comp);
    if (slotSet.has(comp.widget_id)) {
      bySlot[comp.widget_id].push(comp);
    } else if (slotSet.has(comp.component_id)) {
      bySlot[comp.component_id].push(comp);
    } else if (slotSet.has(canonical)) {
      bySlot[canonical].push(comp);
    } else if (foundSlotIds.length === 1 && section.components.length === 1) {
      bySlot[foundSlotIds[0]].push(comp);
    } else {
      unmatched.push(comp);
    }
  }

  return { bySlot, unmatched };
}
