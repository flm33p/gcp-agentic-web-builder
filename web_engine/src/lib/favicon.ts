import { resolveDesignTokens } from "./design-tokens.ts";
import type { DesignTokens } from "../types/openapi.ts";

const HEX_COLOR_RE = /^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/;

/**
 * Validates a hex color string (`#RGB` or `#RRGGBB`) to prevent SVG injection.
 */
export function sanitizeHexColor(
  color: string | undefined,
  fallback: string,
): string {
  const trimmed = (color ?? "").trim();
  if (HEX_COLOR_RE.test(trimmed)) {
    return trimmed;
  }
  return fallback;
}

function expandHexColor(hex: string): [number, number, number] {
  const normalized = hex.slice(1);
  if (normalized.length === 3) {
    const r = Number.parseInt(normalized[0] + normalized[0], 16);
    const g = Number.parseInt(normalized[1] + normalized[1], 16);
    const b = Number.parseInt(normalized[2] + normalized[2], 16);
    return [r, g, b];
  }
  const r = Number.parseInt(normalized.slice(0, 2), 16);
  const g = Number.parseInt(normalized.slice(2, 4), 16);
  const b = Number.parseInt(normalized.slice(4, 6), 16);
  return [r, g, b];
}

function relativeLuminance(hex: string): number {
  const [r, g, b] = expandHexColor(hex).map((channel) => {
    const srgb = channel / 255;
    return srgb <= 0.03928
      ? srgb / 12.92
      : ((srgb + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/**
 * Picks high-contrast text ink (`#FFFFFF` or `#09090B`) using WCAG 2.1 luminance.
 */
export function pickContrastingInk(hexColor: string): "#FFFFFF" | "#09090B" {
  const safeHex = sanitizeHexColor(hexColor, "#2563EB");
  const bgLum = relativeLuminance(safeHex);
  const whiteContrast = (1.0 + 0.05) / (bgLum + 0.05);
  const darkLum = relativeLuminance("#09090B");
  const darkContrast = (bgLum + 0.05) / (darkLum + 0.05);
  return whiteContrast >= darkContrast ? "#FFFFFF" : "#09090B";
}

function escapeXml(value: string): string {
  return value
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&apos;");
}

/**
 * Extracts 1-2 uppercase initials from the primary site title segment.
 */
export function extractSiteInitials(title: string): string {
  const primary = title
    .split(/\s*[·—–|:]\s*|\s+-\s+/)[0]
    ?.trim() ?? "";
  const words = primary.split(/\s+/).filter(Boolean);
  const chars: string[] = [];
  for (const word of words) {
    const match = word.match(/[\p{L}\p{N}]/u);
    if (match?.[0]) {
      chars.push(match[0].toLocaleUpperCase());
      if (chars.length === 2) break;
    }
  }
  return chars.length > 0 ? chars.join("") : "W";
}

/**
 * Builds a clean 64x64 SVG monogram favicon styled with the site's design tokens.
 */
export function buildSiteFaviconSvg(
  title: string,
  tokens: DesignTokens,
): string {
  const resolved = resolveDesignTokens(tokens);
  const primary = sanitizeHexColor(resolved.primary_color, "#2563EB");
  const accent = sanitizeHexColor(resolved.accent_color, "#10B981");
  const ink = pickContrastingInk(primary);
  const initials = escapeXml(extractSiteInitials(title));
  const rx = Math.min(22, Math.max(2, Math.round((resolved.border_radius_px ?? 8) * 1.4)));
  const fontSize = initials.length > 1 ? 27 : 34;
  const showAccentDot = accent.toLowerCase() !== primary.toLowerCase();
  const accentRing = showAccentDot
    ? `<circle cx="51" cy="13" r="5" fill="${accent}" />`
    : "";

  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="2" y="2" width="60" height="60" rx="${rx}" fill="${primary}" />${accentRing}<text x="32" y="33" text-anchor="middle" dominant-baseline="central" fill="${ink}" font-family="system-ui,-apple-system,Segoe UI,Roboto,sans-serif" font-size="${fontSize}" font-weight="700" letter-spacing="-0.5">${initials}</text></svg>`;
}

/**
 * Encodes the dynamic SVG favicon as a safe percent-encoded data URI.
 */
export function buildSiteFaviconDataUri(
  title: string,
  tokens: DesignTokens,
): string {
  return `data:image/svg+xml,${encodeURIComponent(buildSiteFaviconSvg(title, tokens))}`;
}
