import type { LocaleCode, SiteSpec } from "../types/openapi.ts";
import { pickLocalizedText } from "./i18n.ts";
import { buildSandboxSrcDoc, sanitizeSandboxAttributes } from "./sandbox.ts";
import {
  buildDesignTokensStylesheet,
  buildGoogleFontsHref,
} from "./design-tokens.ts";

export interface ZipInputFile {
  path: string;
  content: string | Uint8Array;
}

const CRC32_TABLE: Uint32Array = (() => {
  const table = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let crc = i;
    for (let j = 0; j < 8; j++) {
      crc = (crc & 1) !== 0 ? 0xedb88320 ^ (crc >>> 1) : crc >>> 1;
    }
    table[i] = crc >>> 0;
  }
  return table;
})();

export function crc32(data: Uint8Array): number {
  let crc = 0xffffffff;
  for (let i = 0; i < data.length; i++) {
    crc = CRC32_TABLE[(crc ^ data[i]) & 0xff] ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function escapeHtml(text: string): string {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

/**
 * Assemble a standard PKZIP archive (STORE method 0) in pure TypeScript with valid CRC-32.
 */
export function createZipArchive(files: ZipInputFile[]): Uint8Array {
  const encoder = new TextEncoder();
  const localParts: Uint8Array[] = [];
  const centralParts: Uint8Array[] = [];
  let offset = 0;

  // Deterministic DOS timestamp: 2026-11-17 00:00:00
  const dosTime = 0;
  const dosDate = ((2026 - 1980) << 9) | (11 << 5) | 17;

  for (const file of files) {
    const cleanPath = file.path.replace(/^\/+/, "");
    const nameBytes = encoder.encode(cleanPath);
    const dataBytes =
      typeof file.content === "string"
        ? encoder.encode(file.content)
        : file.content;
    const checksum = crc32(dataBytes);

    // Local File Header (30 bytes + name)
    const localHeader = new Uint8Array(30 + nameBytes.length);
    const lv = new DataView(localHeader.buffer);
    lv.setUint32(0, 0x04034b50, true);
    lv.setUint16(4, 20, true); // Version needed
    lv.setUint16(6, 0x0800, true); // UTF-8 filename flag
    lv.setUint16(8, 0, true); // Compression: STORE
    lv.setUint16(10, dosTime, true);
    lv.setUint16(12, dosDate, true);
    lv.setUint32(14, checksum, true);
    lv.setUint32(18, dataBytes.length, true);
    lv.setUint32(22, dataBytes.length, true);
    lv.setUint16(26, nameBytes.length, true);
    lv.setUint16(28, 0, true);
    localHeader.set(nameBytes, 30);

    localParts.push(localHeader, dataBytes);

    // Central Directory Header (46 bytes + name)
    const centralHeader = new Uint8Array(46 + nameBytes.length);
    const cv = new DataView(centralHeader.buffer);
    cv.setUint32(0, 0x02014b50, true);
    cv.setUint16(4, 20, true);
    cv.setUint16(6, 20, true);
    cv.setUint16(8, 0x0800, true);
    cv.setUint16(10, 0, true);
    cv.setUint16(12, dosTime, true);
    cv.setUint16(14, dosDate, true);
    cv.setUint32(16, checksum, true);
    cv.setUint32(20, dataBytes.length, true);
    cv.setUint32(24, dataBytes.length, true);
    cv.setUint16(28, nameBytes.length, true);
    cv.setUint16(30, 0, true);
    cv.setUint16(32, 0, true);
    cv.setUint16(34, 0, true);
    cv.setUint16(36, 0, true);
    cv.setUint32(38, 0, true);
    cv.setUint32(42, offset, true);
    centralHeader.set(nameBytes, 46);

    centralParts.push(centralHeader);
    offset += localHeader.length + dataBytes.length;
  }

  const centralDirSize = centralParts.reduce((acc, p) => acc + p.length, 0);
  const eocd = new Uint8Array(22);
  const ev = new DataView(eocd.buffer);
  ev.setUint32(0, 0x06054b50, true);
  ev.setUint16(4, 0, true);
  ev.setUint16(6, 0, true);
  ev.setUint16(8, files.length, true);
  ev.setUint16(10, files.length, true);
  ev.setUint32(12, centralDirSize, true);
  ev.setUint32(16, offset, true);
  ev.setUint16(20, 0, true);

  const totalSize = offset + centralDirSize + eocd.length;
  const output = new Uint8Array(totalSize);
  let cursor = 0;
  for (const part of localParts) {
    output.set(part, cursor);
    cursor += part.length;
  }
  for (const part of centralParts) {
    output.set(part, cursor);
    cursor += part.length;
  }
  output.set(eocd, cursor);
  return output;
}

function renderStaticLocaleHtml(
  spec: SiteSpec,
  collections: Record<string, Record<string, unknown>[]>,
  locale: LocaleCode,
  _apiBaseUrl: string,
  rootPrefix: string,
): string {
  const page = spec.pages[0];
  const title = page
    ? pickLocalizedText(page.title_i18n, locale, spec.subdomain)
    : spec.subdomain;
  const description = page
    ? pickLocalizedText(page.meta_description_i18n, locale, "")
    : "";

  const sectionHtml = (page?.sections ?? [])
    .slice()
    .sort((a, b) => a.order - b.order)
    .map((sec) => {
      const secTitle = escapeHtml(
        pickLocalizedText(sec.title_i18n, locale, sec.section_id),
      );
      const compHtml = sec.components
        .map((comp) => {
          const compTitle = escapeHtml(
            String(
              comp.props[`title_${locale}`] ??
                comp.props.title_es ??
                comp.component_kind,
            ),
          );
          if (comp.sandbox_iframe?.enabled) {
            const sandboxAttr = escapeHtml(
              sanitizeSandboxAttributes(comp.sandbox_iframe.sandbox_attributes).join(" "),
            );
            const srcDoc = escapeHtml(
              buildSandboxSrcDoc(comp.sandbox_iframe, spec.design_tokens),
            );
            return `<article class="awb-card" style="padding:1.25rem;margin-bottom:1rem;">
              <h3>${compTitle}</h3>
              <iframe title="${compTitle}" sandbox="${sandboxAttr}" referrerpolicy="no-referrer" srcdoc="${srcDoc}" style="width:100%;min-height:180px;border:0;border-radius:var(--awb-radius);"></iframe>
            </article>`;
          }
          if (comp.collection_name) {
            const items = collections[comp.collection_name] ?? [];
            const cards = items
              .map((item) => {
                const itemTitle = escapeHtml(String(item.title ?? "Item"));
                const itemSummary = escapeHtml(String(item.summary ?? ""));
                const tags = Array.isArray(item.tags)
                  ? item.tags
                      .map(
                        (tag) =>
                          `<span class="awb-badge-accent" style="padding:2px 8px;font-size:.75rem;">${escapeHtml(String(tag))}</span>`,
                      )
                      .join(" ")
                  : "";
                return `<div class="awb-card" style="padding:1rem;">
                  <h4 style="margin:0 0 .5rem;">${itemTitle}</h4>
                  <p style="margin:0 0 .75rem;color:var(--awb-muted);">${itemSummary}</p>
                  <div style="display:flex;gap:.4rem;flex-wrap:wrap;">${tags}</div>
                </div>`;
              })
              .join("");
            return `<div style="margin-bottom:1.5rem;">
              <h3>${compTitle}</h3>
              <div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:1rem;">${cards}</div>
            </div>`;
          }
          return `<article class="awb-card" style="padding:1.25rem;margin-bottom:1rem;" data-widget-id="${escapeHtml(comp.widget_id)}" data-engine="${escapeHtml(comp.engine_type)}">
            <h3>${compTitle}</h3>
          </article>`;
        })
        .join("");
      return `<section style="margin:2rem 0;"><h2>${secTitle}</h2>${compHtml}</section>`;
    })
    .join("");

  const googleFontsHref = buildGoogleFontsHref(
    spec.design_tokens.font_heading,
    spec.design_tokens.font_body,
  );
  const hasBlocks = (page?.blocks?.length ?? 0) > 0;
  const fontsHeadTag = googleFontsHref
    ? `\n  <link rel="stylesheet" href="${escapeHtml(googleFontsHref)}" />`
    : "";

  return `<!doctype html>
<html lang="${locale}" data-awb-theme="${escapeHtml(spec.design_tokens.theme)}">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>${escapeHtml(title)}</title>
  <meta name="description" content="${escapeHtml(description)}" />${fontsHeadTag}
  <link rel="stylesheet" href="${rootPrefix}styles/design-tokens.css" />
  <link rel="stylesheet" href="${rootPrefix}styles/awb-free-blocks.css" />
</head>
<body>
  <main style="max-width:1080px;margin:0 auto;padding:2rem 1.25rem;">
    ${(!hasBlocks || spec.supported_locales.length > 1)
      ? `<header style="display:flex;justify-content:${hasBlocks ? "flex-end" : "space-between"};align-items:center;gap:1rem;flex-wrap:wrap;margin-bottom:2rem;">
      ${hasBlocks ? "" : `<div><h1 style="margin:0;">${escapeHtml(title)}</h1></div>`}
      ${spec.supported_locales.length > 1
        ? `<nav aria-label="Language switch" style="display:flex;gap:.5rem;">
        ${spec.supported_locales.map((l) => `<a class="awb-btn-primary" style="padding:.45rem .8rem;text-decoration:none;" href="${rootPrefix}${l}/index.html">${l.toUpperCase()}</a>`).join("\n        ")}
      </nav>`
        : ""}
    </header>`
      : ""}
    ${hasBlocks
      ? [...(page?.blocks ?? [])].sort((a, b) => a.order - b.order).map((blk) => {
          if (blk.kind === "free_html") {
            const rawHtml = blk.html_i18n[locale] ?? blk.html_i18n[spec.default_locale] ?? "";
            const styleTag = blk.scoped_css ? `<style>${blk.scoped_css}</style>` : "";
            return `<section data-awb-block="${escapeHtml(blk.block_id)}" style="margin-bottom:1.5rem;">${styleTag}${rawHtml}</section>`;
          }
          if (blk.kind === "sandbox_iframe" && blk.sandbox_iframe?.enabled) {
            const srcDoc = escapeHtml(buildSandboxSrcDoc(blk.sandbox_iframe, spec.design_tokens));
            const hPx = Math.max(160, Math.min(900, blk.sandbox_iframe.height_px ?? 320));
            return `<iframe sandbox="allow-scripts" referrerpolicy="no-referrer" srcdoc="${srcDoc}" style="width:100%;height:${hPx}px;border:0;border-radius:var(--awb-radius);"></iframe>`;
          }
          if (blk.kind === "special_slot" && blk.component) {
            const c = blk.component;
            const cTitle = escapeHtml(String(c.props[`title_${locale}`] ?? c.props.title ?? c.component_kind));
            return `<article class="awb-card" style="padding:1.25rem;margin-bottom:1rem;"><h3>${cTitle}</h3><p style="color:var(--awb-muted);"><code>${escapeHtml(c.engine_type)}</code></p></article>`;
          }
          return "";
        }).join("\n")
      : sectionHtml}
  </main>
</body>
</html>
`;
}

export function generateStaticSiteFiles(
  spec: SiteSpec,
  collections: Record<string, Record<string, unknown>[]>,
  _apiBaseUrl = "",
): ZipInputFile[] {
  const files: ZipInputFile[] = [
    {
      path: "README.md",
      content: `# ${spec.subdomain} — Exported Static Package\n\n- Site ID: \`${spec.site_id}\`\n- Design Tokens Theme: \`${spec.design_tokens.theme}\`\n- Locales: ${spec.supported_locales.join(", ")}\n- Ready for Cloudflare Pages (\`wrangler pages deploy dist\`) or GitHub Pages.\n`,
    },
    {
      path: "package.json",
      content: JSON.stringify(
        {
          name: `exported-site-${spec.subdomain}`,
          version: `0.1.${spec.version}`,
          private: true,
          type: "module",
          scripts: {
            dev: "astro dev",
            build: "astro build",
            preview: "astro preview",
          },
          dependencies: {
            astro: "^5.1.0",
            react: "^19.0.0",
            "react-dom": "^19.0.0",
          },
        },
        null,
        2,
      ),
    },
    {
      path: "astro.config.mjs",
      content:
        'import { defineConfig } from "astro/config";\nexport default defineConfig({ output: "static" });\n',
    },
    {
      path: "wrangler.toml",
      content: `name = "${spec.subdomain}"\ncompatibility_date = "2026-01-01"\npages_build_output_dir = "."\n`,
    },
    {
      path: "styles/design-tokens.css",
      content: buildDesignTokensStylesheet(spec.design_tokens),
    },
    {
      path: "styles/awb-free-blocks.css",
      content:
        ".awb-hero{background:var(--awb-surface);border:1px solid var(--awb-border);border-radius:var(--awb-radius);padding:2.5rem 1.75rem;}.awb-eyebrow{display:inline-flex;padding:.25rem .75rem;font-size:.75rem;font-weight:700;text-transform:uppercase;border:1px solid var(--awb-border);border-radius:999px;}.awb-title{font-family:var(--awb-font-heading),system-ui,sans-serif;font-weight:800;color:var(--awb-text);}.awb-subtitle{color:var(--awb-muted);}.awb-actions{display:flex;flex-wrap:wrap;gap:.75rem;margin-top:1.5rem;}.awb-grid,.awb-grid-2,.awb-grid-3,.awb-prompt-grid,.awb-bento,.awb-bento-1-2{display:grid;gap:1rem;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));}.awb-card,.awb-prompt-card,.awb-window,.awb-showcase-stage{background:var(--awb-surface);border:1px solid var(--awb-border);border-radius:var(--awb-radius);padding:1.25rem;}\n",
    },
    {
      path: "data/site-spec.json",
      content: JSON.stringify(spec, null, 2),
    },
  ];

  for (const [colName, items] of Object.entries(collections)) {
    files.push({
      path: `data/collections/${colName}.json`,
      content: JSON.stringify(items, null, 2),
    });
  }

  files.push({
    path: "index.html",
    content: renderStaticLocaleHtml(
      spec,
      collections,
      spec.default_locale,
      "",
      "",
    ),
  });

  for (const loc of spec.supported_locales) {
    files.push({
      path: `${loc}/index.html`,
      content: renderStaticLocaleHtml(spec, collections, loc, "", "../"),
    });
  }

  return files;
}

export function exportSiteToZip(
  spec: SiteSpec,
  collections: Record<string, Record<string, unknown>[]>,
  _apiBaseUrl = "",
): Uint8Array {
  return createZipArchive(
    generateStaticSiteFiles(spec, collections, ""),
  );
}
