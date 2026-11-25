import type {
  CustomStyleTheme,
  DesignTokens,
  SiteSpec,
  StyleTheme,
} from "../types/openapi.ts";

export interface ReferoThemePreset {
  theme: StyleTheme;
  label: string;
  descriptionEs: string;
  descriptionEn: string;
  primary_color: string;
  accent_color: string;
  background_color: string;
  surface_color: string;
  text_color: string;
  muted_color: string;
  active_bg_color: string;
  active_text_color: string;
  border_color: string;
  font_heading: string;
  font_body: string;
  border_radius_px: number;
  color_scheme: "light" | "dark";
}

const HEX_COLOR_RE = /^#[0-9A-Fa-f]{6}$/;

export function hexToRgb(hexColor: string): [number, number, number] | null {
  const cleaned = hexColor.trim();
  if (!HEX_COLOR_RE.test(cleaned)) return null;
  return [
    Number.parseInt(cleaned.slice(1, 3), 16),
    Number.parseInt(cleaned.slice(3, 5), 16),
    Number.parseInt(cleaned.slice(5, 7), 16),
  ];
}

function linearizeChannel(channel8Bit: number): number {
  const srgb = channel8Bit / 255;
  if (srgb <= 0.04045) {
    return srgb / 12.92;
  }
  return Math.pow((srgb + 0.055) / 1.055, 2.4);
}

export function relativeLuminance(hexColor: string): number {
  const rgb = hexToRgb(hexColor);
  if (!rgb) return 0;
  return (
    0.2126 * linearizeChannel(rgb[0]) +
    0.7152 * linearizeChannel(rgb[1]) +
    0.0722 * linearizeChannel(rgb[2])
  );
}

export function contrastRatio(colorA: string, colorB: string): number {
  const lumA = relativeLuminance(colorA);
  const lumB = relativeLuminance(colorB);
  const lighter = Math.max(lumA, lumB);
  const darker = Math.min(lumA, lumB);
  return Math.round(((lighter + 0.05) / (darker + 0.05)) * 100) / 100;
}

export function pickAccessibleTextColor(bgHex: string): "#FFFFFF" | "#0F172A" {
  const ratioWhite = contrastRatio("#FFFFFF", bgHex);
  const ratioDark = contrastRatio("#0F172A", bgHex);
  return ratioWhite >= ratioDark ? "#FFFFFF" : "#0F172A";
}

export function inferColorScheme(bgHex: string): "light" | "dark" {
  return relativeLuminance(bgHex) > 0.4 ? "light" : "dark";
}

export const STYLES_REFERO_PRESETS: Record<StyleTheme, ReferoThemePreset> = {
  minimal: {
    theme: "minimal",
    label: "Minimal Editorial",
    descriptionEs: "Tipografía limpia, alto contraste claro y rejilla editorial.",
    descriptionEn: "Crisp typography, light high-contrast editorial grid.",
    primary_color: "#18181B",
    accent_color: "#2563EB",
    background_color: "#FFFFFF",
    surface_color: "#F4F4F5",
    text_color: "#18181B",
    muted_color: "#52525B",
    active_bg_color: "#18181B",
    active_text_color: "#FFFFFF",
    border_color: "rgba(24, 24, 27, 0.14)",
    font_heading: "Plus Jakarta Sans",
    font_body: "Inter",
    border_radius_px: 8,
    color_scheme: "light",
  },
  terminal: {
    theme: "terminal",
    label: "Terminal Phosphor",
    descriptionEs: "Modo consola con acentos fosforescentes y fuente monoespaciada.",
    descriptionEn: "Console dark theme with phosphor accents and monospace headings.",
    primary_color: "#22C55E",
    accent_color: "#10B981",
    background_color: "#09090B",
    surface_color: "#18181B",
    text_color: "#F4F4F5",
    muted_color: "#A1A1AA",
    active_bg_color: "#22C55E",
    active_text_color: "#09090B",
    border_color: "rgba(34, 197, 94, 0.30)",
    font_heading: "JetBrains Mono",
    font_body: "Inter",
    border_radius_px: 6,
    color_scheme: "dark",
  },
  bento: {
    theme: "bento",
    label: "Bento Studio",
    descriptionEs: "Tarjetas modulares en cuadrícula bento sobre azul noche.",
    descriptionEn: "Modular bento cards over deep midnight blue surfaces.",
    primary_color: "#2563EB",
    accent_color: "#10B981",
    background_color: "#0B0F19",
    surface_color: "#111827",
    text_color: "#F8FAFC",
    muted_color: "#94A3B8",
    active_bg_color: "#2563EB",
    active_text_color: "#FFFFFF",
    border_color: "rgba(148, 163, 184, 0.22)",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 12,
    color_scheme: "dark",
  },
  brutalist: {
    theme: "brutalist",
    label: "Brutalist Poster",
    descriptionEs: "Bordes sólidos de alto impacto, contraste ácido y sombras duras.",
    descriptionEn: "Bold solid borders, vivid contrast, and hard geometric shadows.",
    primary_color: "#B91C1C",
    accent_color: "#CA8A04",
    background_color: "#FFFBEB",
    surface_color: "#FEF3C7",
    text_color: "#18181B",
    muted_color: "#3F3F46",
    active_bg_color: "#18181B",
    active_text_color: "#FEF08A",
    border_color: "#18181B",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 0,
    color_scheme: "light",
  },
};

export const ALL_STYLE_THEMES: StyleTheme[] = [
  "minimal",
  "terminal",
  "bento",
  "brutalist",
];

export const BUILTIN_CUSTOM_STYLES: CustomStyleTheme[] = ALL_STYLE_THEMES.map(
  (themeKey) => {
    const preset = STYLES_REFERO_PRESETS[themeKey];
    return {
      style_id: preset.theme,
      name: preset.label,
      description: preset.descriptionEn,
      is_builtin: true,
      base_preset: preset.theme,
      primary_color: preset.primary_color,
      accent_color: preset.accent_color,
      background_color: preset.background_color,
      surface_color: preset.surface_color,
      text_color: preset.text_color,
      muted_text_color: preset.muted_color,
      active_bg_color: preset.active_bg_color,
      active_text_color: preset.active_text_color,
      font_heading: preset.font_heading,
      font_body: preset.font_body,
      border_radius_px: preset.border_radius_px,
    };
  },
);

export function customStyleToDesignTokens(style: CustomStyleTheme): DesignTokens {
  return {
    theme: style.base_preset,
    style_id: style.style_id,
    style_name: style.name,
    primary_color: style.primary_color,
    accent_color: style.accent_color,
    background_color: style.background_color,
    surface_color: style.surface_color,
    text_color: style.text_color,
    muted_text_color: style.muted_text_color,
    active_bg_color: style.active_bg_color,
    active_text_color: style.active_text_color,
    font_heading: style.font_heading,
    font_body: style.font_body,
    border_radius_px: style.border_radius_px,
  };
}

export function getSelectableStyles(
  spec: Pick<SiteSpec, "available_styles" | "design_tokens">,
): CustomStyleTheme[] {
  const baseList =
    Array.isArray(spec.available_styles) && spec.available_styles.length > 0
      ? [...spec.available_styles]
      : [...BUILTIN_CUSTOM_STYLES];

  const activeId = spec.design_tokens.style_id || spec.design_tokens.theme;
  if (!baseList.some((s) => s.style_id === activeId)) {
    const preset =
      STYLES_REFERO_PRESETS[spec.design_tokens.theme] ?? STYLES_REFERO_PRESETS.bento;
    baseList.push({
      style_id: activeId,
      name: spec.design_tokens.style_name || preset.label,
      description: preset.descriptionEn,
      is_builtin: false,
      base_preset: spec.design_tokens.theme,
      primary_color: spec.design_tokens.primary_color,
      accent_color: spec.design_tokens.accent_color,
      background_color: spec.design_tokens.background_color,
      surface_color: spec.design_tokens.surface_color,
      text_color: spec.design_tokens.text_color ?? preset.text_color,
      muted_text_color: spec.design_tokens.muted_text_color ?? preset.muted_color,
      active_bg_color: spec.design_tokens.active_bg_color ?? preset.active_bg_color,
      active_text_color:
        spec.design_tokens.active_text_color ?? preset.active_text_color,
      font_heading: spec.design_tokens.font_heading,
      font_body: spec.design_tokens.font_body,
      border_radius_px: spec.design_tokens.border_radius_px,
    });
  }
  return baseList;
}

/**
 * Merge a SiteSpec's DesignTokens with a selected Styles Refero preset or CustomStyleTheme.
 */
export function resolveDesignTokens(
  baseTokens: DesignTokens,
  overrideThemeOrStyle?: StyleTheme | CustomStyleTheme | string | null,
  availableStyles?: CustomStyleTheme[],
): DesignTokens {
  if (!overrideThemeOrStyle) {
    return {
      ...baseTokens,
      style_id: baseTokens.style_id ?? baseTokens.theme,
    };
  }

  if (typeof overrideThemeOrStyle === "object") {
    return customStyleToDesignTokens(overrideThemeOrStyle);
  }

  const matchedCustom = availableStyles?.find(
    (s) => s.style_id === overrideThemeOrStyle,
  );
  if (matchedCustom) {
    return customStyleToDesignTokens(matchedCustom);
  }

  const preset = STYLES_REFERO_PRESETS[overrideThemeOrStyle as StyleTheme];
  if (preset) {
    if (
      overrideThemeOrStyle === baseTokens.theme &&
      (!baseTokens.style_id || baseTokens.style_id === baseTokens.theme)
    ) {
      return {
        ...baseTokens,
        theme: preset.theme,
        style_id: baseTokens.style_id ?? preset.theme,
        style_name: baseTokens.style_name ?? preset.label,
      };
    }
    return {
      theme: preset.theme,
      style_id: preset.theme,
      style_name: preset.label,
      primary_color: preset.primary_color,
      accent_color: preset.accent_color,
      background_color: preset.background_color,
      surface_color: preset.surface_color,
      text_color: preset.text_color,
      muted_text_color: preset.muted_color,
      active_bg_color: preset.active_bg_color,
      active_text_color: preset.active_text_color,
      font_heading: preset.font_heading,
      font_body: preset.font_body,
      border_radius_px: preset.border_radius_px,
    };
  }

  return {
    ...baseTokens,
    style_id: baseTokens.style_id ?? baseTokens.theme,
  };
}

function ensureAccessiblePair(
  fgHex: string,
  bgHex: string,
  minRatio = 4.5,
): string {
  if (!hexToRgb(fgHex) || !hexToRgb(bgHex)) {
    return fgHex;
  }
  return contrastRatio(fgHex, bgHex) >= minRatio
    ? fgHex
    : pickAccessibleTextColor(bgHex);
}

/**
 * Convert DesignTokens into WCAG-AA-verified CSS custom properties consumed by Tailwind & Refero styles.
 */
export function designTokensToCssVars(
  tokens: DesignTokens,
): Record<string, string> {
  const preset =
    STYLES_REFERO_PRESETS[tokens.theme] ?? STYLES_REFERO_PRESETS.bento;
  const bg = tokens.background_color || preset.background_color;
  const surface = tokens.surface_color || preset.surface_color;
  const primary = tokens.primary_color || preset.primary_color;
  const rawText = tokens.text_color || preset.text_color;
  const textColor = ensureAccessiblePair(rawText, bg, 4.5);

  const rawActiveBg = tokens.active_bg_color || primary || preset.active_bg_color;
  const rawActiveText =
    tokens.active_text_color || preset.active_text_color;
  const activeText = ensureAccessiblePair(rawActiveText, rawActiveBg, 4.5);
  const primaryText = pickAccessibleTextColor(primary);

  const rawMuted = tokens.muted_text_color || preset.muted_color;
  let mutedColor = rawMuted;
  if (hexToRgb(rawMuted) && hexToRgb(bg) && contrastRatio(rawMuted, bg) < 3.0) {
    mutedColor = inferColorScheme(bg) === "dark" ? "#CBD5E1" : "#334155";
  }

  const colorScheme = hexToRgb(bg)
    ? inferColorScheme(bg)
    : preset.color_scheme;

  const borderColor =
    tokens.theme === "brutalist"
      ? textColor
      : colorScheme === "light"
        ? "rgba(24, 24, 27, 0.16)"
        : "rgba(148, 163, 184, 0.24)";

  return {
    "--refero-primary": primary,
    "--refero-primary-text": primaryText,
    "--refero-accent": tokens.accent_color || preset.accent_color,
    "--refero-bg": bg,
    "--refero-surface": surface,
    "--refero-text": textColor,
    "--refero-muted": mutedColor,
    "--refero-border": borderColor,
    "--refero-active-bg": rawActiveBg,
    "--refero-active-text": activeText,
    "--refero-font-heading": tokens.font_heading || preset.font_heading,
    "--refero-font-body": tokens.font_body || preset.font_body,
    "--refero-radius": `${tokens.border_radius_px}px`,
    "--refero-color-scheme": colorScheme,
  };
}

/**
 * Serialize complete Styles Refero CSS stylesheet for SSR injection and .zip export.
 */
export function buildReferoThemeStylesheet(tokens: DesignTokens): string {
  const vars = designTokensToCssVars(tokens);
  const varLines = Object.entries(vars)
    .map(([k, v]) => `  ${k}: ${v};`)
    .join("\n");

  const shadowRule =
    tokens.theme === "brutalist"
      ? `box-shadow: 4px 4px 0px ${vars["--refero-text"]}; border: 2px solid ${vars["--refero-text"]};`
      : "box-shadow: 0 10px 30px -12px rgba(2, 6, 23, 0.35); border: 1px solid var(--refero-border);";

  return `:root {\n${varLines}\n  color-scheme: ${vars["--refero-color-scheme"]};\n}\n
*, *::before, *::after { box-sizing: border-box; }
body {
  margin: 0;
  background-color: var(--refero-bg);
  color: var(--refero-text);
  font-family: var(--refero-font-body), system-ui, -apple-system, sans-serif;
  line-height: 1.6;
}
h1, h2, h3, h4 {
  font-family: var(--refero-font-heading), system-ui, sans-serif;
  letter-spacing: -0.02em;
}
.refero-card {
  background-color: var(--refero-surface);
  color: var(--refero-text);
  border-radius: var(--refero-radius);
  ${shadowRule}
}
.refero-btn-primary {
  background-color: var(--refero-primary);
  color: var(--refero-primary-text);
  border-radius: var(--refero-radius);
  border: ${tokens.theme === "brutalist" ? `2px solid ${vars["--refero-text"]}` : "1px solid transparent"};
}
.refero-pill-active {
  background-color: var(--refero-active-bg);
  color: var(--refero-active-text);
  border: 1px solid var(--refero-active-bg);
  border-radius: var(--refero-radius);
}
.refero-badge-accent {
  background-color: color-mix(in srgb, var(--refero-accent) 18%, transparent);
  color: var(--refero-accent);
  border: 1px solid color-mix(in srgb, var(--refero-accent) 45%, transparent);
  border-radius: var(--refero-radius);
}
`;
}
