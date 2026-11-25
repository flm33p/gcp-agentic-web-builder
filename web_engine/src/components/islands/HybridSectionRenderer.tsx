import { createElement, type CSSProperties, type ReactNode } from "react";
import type { ComponentSpec, LocaleCode, PageSectionSpec } from "../../types/openapi.ts";
import {
  type HybridNode,
  matchComponentsToSlots,
  parseHybridHtml,
  parseInlineStyle,
} from "../../lib/hybrid-section.ts";

export interface HybridSectionRendererProps {
  section: PageSectionSpec;
  locale: LocaleCode;
  renderComponent: (comp: ComponentSpec) => ReactNode;
}

const ATTR_TO_REACT_PROP: Record<string, string> = {
  class: "className",
  for: "htmlFor",
  tabindex: "tabIndex",
  readonly: "readOnly",
  maxlength: "maxLength",
  colspan: "colSpan",
  rowspan: "rowSpan",
  srcset: "srcSet",
  referrerpolicy: "referrerPolicy",
  viewbox: "viewBox",
  preserveaspectratio: "preserveAspectRatio",
  fillrule: "fillRule",
  "fill-rule": "fillRule",
  cliprule: "clipRule",
  "clip-rule": "clipRule",
  strokewidth: "strokeWidth",
  "stroke-width": "strokeWidth",
  strokelinecap: "strokeLinecap",
  "stroke-linecap": "strokeLinecap",
  strokelinejoin: "strokeLinejoin",
  "stroke-linejoin": "strokeLinejoin",
  strokeopacity: "strokeOpacity",
  "stroke-opacity": "strokeOpacity",
  fillopacity: "fillOpacity",
  "fill-opacity": "fillOpacity",
  ariahidden: "aria-hidden",
};

function toReactProps(
  attrs: Record<string, string>,
  key: string,
): Record<string, unknown> {
  const props: Record<string, unknown> = { key };
  for (const [rawName, val] of Object.entries(attrs)) {
    if (rawName === "style") {
      props.style = parseInlineStyle(val) as CSSProperties;
      continue;
    }
    if (rawName === "loading" && val) {
      props.loading = val;
      continue;
    }
    if (rawName === "controls" || rawName === "open" || rawName === "muted" || rawName === "loop") {
      props[rawName] = true;
      continue;
    }
    if (rawName === "target" && val === "_blank") {
      props.target = "_blank";
      props.rel = attrs.rel || "noopener noreferrer";
      continue;
    }
    const mapped = ATTR_TO_REACT_PROP[rawName] ?? rawName;
    props[mapped] = val;
  }
  return props;
}

function collectFoundSlots(nodes: HybridNode[], out: string[] = []): string[] {
  for (const node of nodes) {
    if (node.kind === "slot") {
      if (!out.includes(node.slotId)) {
        out.push(node.slotId);
      }
    } else if (node.kind === "element") {
      collectFoundSlots(node.children, out);
    }
  }
  return out;
}

export function HybridSectionRenderer({
  section,
  locale,
  renderComponent,
}: HybridSectionRendererProps) {
  const rawHtml =
    (locale === "es" ? section.html_template_es : section.html_template_en) ??
    section.html_template_es ??
    section.html_template_en ??
    "";

  const ast = parseHybridHtml(rawHtml);
  if (ast.length === 0) {
    return null;
  }

  const foundSlots = collectFoundSlots(ast);
  const { bySlot, unmatched } = matchComponentsToSlots(section, foundSlots);

  const renderNodes = (nodes: HybridNode[], prefix: string): ReactNode[] =>
    nodes.map((node, idx) => {
      const key = `${prefix}-${idx}`;
      if (node.kind === "text") {
        return node.text;
      }
      if (node.kind === "slot") {
        const slotComponents = bySlot[node.slotId] ?? [];
        const slotProps = toReactProps(node.attrs, key);
        return createElement(
          node.tag || "div",
          slotProps,
          slotComponents.map((comp) => renderComponent(comp)),
        );
      }
      const elemProps = toReactProps(node.attrs, key);
      const children = renderNodes(node.children, key);
      return createElement(
        node.tag,
        elemProps,
        children.length > 0 ? children : undefined,
      );
    });

  return (
    <div className="awb-hybrid-section space-y-6">
      {renderNodes(ast, section.section_id)}
      {unmatched.length > 0 && (
        <div className="space-y-4">
          {unmatched.map((comp) => renderComponent(comp))}
        </div>
      )}
    </div>
  );
}
