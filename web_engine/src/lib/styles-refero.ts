import type { DesignTokens, StyleTheme } from "../types/openapi.ts";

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
  border_color: string;
  font_heading: string;
  font_body: string;
  border_radius_px: number;
  color_scheme: "light" | "dark";
}

export const STYLES_REFERO_PRESETS: Record<StyleTheme, ReferoThemePreset> = {
  minimal: {
    theme: "minimal",
    label: "Minimal Editorial",
    descriptionEs: "Tipografía limpia, alto contraste claro y rejilla editorial.",
    descriptionEn: "Crisp typography, light high-contrast editorial grid.",
    primary_color: "#18181B",
    accent_color: "#3B82F6",
    background_color: "#FFFFFF",
    surface_color: "#F4F4F5",
    text_color: "#09090B",
    muted_color: "#52525B",
    border_color: "rgba(24, 24, 27, 0.14)",
    font_heading: "Plus Jakarta Sans",
    font_body: "Inter",
    border_radius_px: 8,
    color_scheme: "light",
  },
  terminal: {
    theme: "terminal",
    label: "Terminal Matrix",
    descriptionEs: "Modo consola hacker con acentos fosforescentes y fuente monoespaciada.",
    descriptionEn: "Console dark theme with phosphor accents and monospace headings.",
    primary_color: "#22C55E",
    accent_color: "#10B981",
    background_color: "#09090B",
    surface_color: "#18181B",
    text_color: "#E4E4E7",
    muted_color: "#A1A1AA",
    border_color: "rgba(34, 197, 94, 0.30)",
    font_heading: "JetBrains Mono",
    font_body: "JetBrains Mono",
    border_radius_px: 4,
    color_scheme: "dark",
  },
  bento: {
    theme: "bento",
    label: "Bento Dark SaaS",
    descriptionEs: "Tarjetas modulares en cuadrícula bento sobre azul noche.",
    descriptionEn: "Modular bento cards over deep midnight blue surfaces.",
    primary_color: "#2563EB",
    accent_color: "#10B981",
    background_color: "#0B0F19",
    surface_color: "#111827",
    text_color: "#F8FAFC",
    muted_color: "#94A3B8",
    border_color: "rgba(148, 163, 184, 0.22)",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 16,
    color_scheme: "dark",
  },
  brutalist: {
    theme: "brutalist",
    label: "Neo Brutalist",
    descriptionEs: "Bordes sólidos de alto impacto, contraste ácido y sombras duras.",
    descriptionEn: "Bold solid borders, vivid contrast, and hard geometric shadows.",
    primary_color: "#EF4444",
    accent_color: "#FACC15",
    background_color: "#FFFBEB",
    surface_color: "#FEF3C7",
    text_color: "#111827",
    muted_color: "#374151",
    border_color: "#111827",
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

/**
 * Merge a SiteSpec's DesignTokens with a selected Styles Refero preset override.
 */
export function resolveDesignTokens(
  baseTokens: DesignTokens,
  overrideTheme?: StyleTheme | null,
): DesignTokens {
  const activeTheme = overrideTheme ?? baseTokens.theme;
  const preset = STYLES_REFERO_PRESETS[activeTheme];
  if (overrideTheme && overrideTheme !== baseTokens.theme) {
    return {
      theme: preset.theme,
      primary_color: preset.primary_color,
      accent_color: preset.accent_color,
      background_color: preset.background_color,
      surface_color: preset.surface_color,
      font_heading: preset.font_heading,
      font_body: preset.font_body,
      border_radius_px: preset.border_radius_px,
    };
  }
  return {
    ...baseTokens,
    theme: activeTheme,
  };
}

/**
 * Convert DesignTokens into CSS custom properties consumed by Tailwind & Refero styles.
 */
export function designTokensToCssVars(
  tokens: DesignTokens,
): Record<string, string> {
  const preset = STYLES_REFERO_PRESETS[tokens.theme] ?? STYLES_REFERO_PRESETS.bento;
  return {
    "--refero-primary": tokens.primary_color,
    "--refero-accent": tokens.accent_color,
    "--refero-bg": tokens.background_color,
    "--refero-surface": tokens.surface_color,
    "--refero-text": preset.text_color,
    "--refero-muted": preset.muted_color,
    "--refero-border": preset.border_color,
    "--refero-font-heading": tokens.font_heading,
    "--refero-font-body": tokens.font_body,
    "--refero-radius": `${tokens.border_radius_px}px`,
    "--refero-color-scheme": preset.color_scheme,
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
      ? "box-shadow: 4px 4px 0px #111827; border: 2px solid #111827;"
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
  color: #ffffff;
  border-radius: var(--refero-radius);
  border: ${tokens.theme === "brutalist" ? "2px solid #111827" : "1px solid transparent"};
}
.refero-badge-accent {
  background-color: color-mix(in srgb, var(--refero-accent) 18%, transparent);
  color: var(--refero-accent);
  border: 1px solid color-mix(in srgb, var(--refero-accent) 45%, transparent);
  border-radius: var(--refero-radius);
}
`;
}
