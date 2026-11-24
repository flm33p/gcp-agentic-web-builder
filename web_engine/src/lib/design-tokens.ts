import type { ColorSchemeMode, DesignTokens, StyleTheme } from "../types/openapi.ts";

export interface DesignThemePreset {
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
  color_scheme: ColorSchemeMode;
}

export const DESIGN_THEME_PRESETS: Record<StyleTheme, DesignThemePreset> = {
  minimal: {
    theme: "minimal",
    label: "Minimal",
    descriptionEs: "Claro limpio editorial",
    descriptionEn: "Clean light studio",
    primary_color: "#111827",
    accent_color: "#2563eb",
    background_color: "#f8fafc",
    surface_color: "#ffffff",
    text_color: "#0f172a",
    muted_color: "#64748b",
    border_color: "#e2e8f0",
    font_heading: "Inter",
    font_body: "Inter",
    border_radius_px: 8,
    color_scheme: "light",
  },
  terminal: {
    theme: "terminal",
    label: "Terminal",
    descriptionEs: "Monoespaciado fósforo verde",
    descriptionEn: "Neon green monospace",
    primary_color: "#22c55e",
    accent_color: "#86efac",
    background_color: "#090e0a",
    surface_color: "#111c13",
    text_color: "#dcfce7",
    muted_color: "#86efac",
    border_color: "rgba(34, 197, 94, 0.34)",
    font_heading: "JetBrains Mono",
    font_body: "JetBrains Mono",
    border_radius_px: 4,
    color_scheme: "dark",
  },
  bento: {
    theme: "bento",
    label: "Bento",
    descriptionEs: "Tarjetas modulares en grid",
    descriptionEn: "Modular bento grid",
    primary_color: "#2563eb",
    accent_color: "#10b981",
    background_color: "#0b0f19",
    surface_color: "#131b2e",
    text_color: "#f8fafc",
    muted_color: "#94a3b8",
    border_color: "rgba(148, 163, 184, 0.22)",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 16,
    color_scheme: "dark",
  },
  brutalist: {
    theme: "brutalist",
    label: "Brutalist",
    descriptionEs: "Alto contraste geométrico",
    descriptionEn: "High-contrast geometric",
    primary_color: "#ea580c",
    accent_color: "#18181b",
    background_color: "#fffbeb",
    surface_color: "#ffffff",
    text_color: "#18181b",
    muted_color: "#52525b",
    border_color: "#18181b",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 0,
    color_scheme: "light",
  },
  obsidian: {
    theme: "obsidian",
    label: "Obsidian",
    descriptionEs: "Estudio oscuro ejecutivo",
    descriptionEn: "Deep dark studio",
    primary_color: "#8b5cf6",
    accent_color: "#38bdf8",
    background_color: "#09090b",
    surface_color: "#18181b",
    text_color: "#fafafa",
    muted_color: "#a1a1aa",
    border_color: "#27272a",
    font_heading: "Inter",
    font_body: "Inter",
    border_radius_px: 12,
    color_scheme: "dark",
  },
  editorial: {
    theme: "editorial",
    label: "Editorial",
    descriptionEs: "Revista serif cálida",
    descriptionEn: "Warm print editorial",
    primary_color: "#b45309",
    accent_color: "#1e293b",
    background_color: "#faf7f2",
    surface_color: "#ffffff",
    text_color: "#1c1917",
    muted_color: "#78716c",
    border_color: "#e7e5e4",
    font_heading: "Georgia",
    font_body: "Source Sans 3",
    border_radius_px: 6,
    color_scheme: "light",
  },
  swiss: {
    theme: "swiss",
    label: "Swiss",
    descriptionEs: "Tipografía suiza precisa",
    descriptionEn: "Swiss typographic precision",
    primary_color: "#dc2626",
    accent_color: "#18181b",
    background_color: "#ffffff",
    surface_color: "#f4f4f5",
    text_color: "#09090b",
    muted_color: "#52525b",
    border_color: "#d4d4d8",
    font_heading: "Helvetica Neue",
    font_body: "Inter",
    border_radius_px: 2,
    color_scheme: "light",
  },
  nordic: {
    theme: "nordic",
    label: "Nordic",
    descriptionEs: "Superficies árticas claras",
    descriptionEn: "Arctic crisp slate",
    primary_color: "#0284c7",
    accent_color: "#0d9488",
    background_color: "#f1f5f9",
    surface_color: "#ffffff",
    text_color: "#0f172a",
    muted_color: "#475569",
    border_color: "#cbd5e1",
    font_heading: "Manrope",
    font_body: "Inter",
    border_radius_px: 14,
    color_scheme: "light",
  },
};

export const ALL_STYLE_THEMES: StyleTheme[] = [
  "minimal",
  "terminal",
  "bento",
  "brutalist",
  "obsidian",
  "editorial",
  "swiss",
  "nordic",
];

/**
 * Merge a SiteSpec's DesignTokens with a selected preset override.
 */
export function resolveDesignTokens(
  baseTokens: DesignTokens,
  themeOverride?: StyleTheme | null,
): DesignTokens {
  const activeTheme = themeOverride ?? baseTokens.theme ?? "bento";
  const preset = DESIGN_THEME_PRESETS[activeTheme] ?? DESIGN_THEME_PRESETS.bento;
  if (themeOverride && themeOverride !== baseTokens.theme) {
    return {
      ...baseTokens,
      theme: activeTheme,
      primary_color: preset.primary_color,
      accent_color: preset.accent_color,
      background_color: preset.background_color,
      surface_color: preset.surface_color,
      text_color: preset.text_color,
      muted_color: preset.muted_color,
      border_color: preset.border_color,
      font_heading: preset.font_heading,
      font_body: preset.font_body,
      border_radius_px: preset.border_radius_px,
      color_scheme: preset.color_scheme,
    };
  }
  return {
    theme: activeTheme,
    primary_color: baseTokens.primary_color || preset.primary_color,
    accent_color: baseTokens.accent_color || preset.accent_color,
    background_color: baseTokens.background_color || preset.background_color,
    surface_color: baseTokens.surface_color || preset.surface_color,
    text_color: baseTokens.text_color || preset.text_color,
    muted_color: baseTokens.muted_color || preset.muted_color,
    border_color: baseTokens.border_color || preset.border_color,
    font_heading: baseTokens.font_heading || preset.font_heading,
    font_body: baseTokens.font_body || preset.font_body,
    border_radius_px: baseTokens.border_radius_px ?? preset.border_radius_px,
    color_scheme: baseTokens.color_scheme ?? preset.color_scheme,
    custom_design_md: baseTokens.custom_design_md ?? null,
    custom_css_vars: baseTokens.custom_css_vars ?? {},
  };
}

/**
 * Convert DesignTokens into `--awb-*` CSS custom properties consumed by Tailwind & semantic `.awb-*` classes.
 */
export function designTokensToCssVars(
  tokens: DesignTokens,
): Record<string, string> {
  const preset = DESIGN_THEME_PRESETS[tokens.theme] ?? DESIGN_THEME_PRESETS.bento;
  const vars: Record<string, string> = {
    "--awb-primary": tokens.primary_color || preset.primary_color,
    "--awb-accent": tokens.accent_color || preset.accent_color,
    "--awb-bg": tokens.background_color || preset.background_color,
    "--awb-surface": tokens.surface_color || preset.surface_color,
    "--awb-text": tokens.text_color || preset.text_color,
    "--awb-muted": tokens.muted_color || preset.muted_color,
    "--awb-border": tokens.border_color || preset.border_color,
    "--awb-font-heading": tokens.font_heading || preset.font_heading,
    "--awb-font-body": tokens.font_body || preset.font_body,
    "--awb-radius": `${tokens.border_radius_px ?? preset.border_radius_px}px`,
    "--awb-color-scheme": tokens.color_scheme ?? preset.color_scheme,
  };
  if (tokens.custom_css_vars) {
    for (const [key, val] of Object.entries(tokens.custom_css_vars)) {
      if (key.startsWith("--") && typeof val === "string") {
        vars[key] = val;
      }
    }
  }
  return vars;
}

/**
 * Serialize complete Design Tokens stylesheet for SSR injection, sandbox iframes, and .zip export.
 */
export function buildDesignTokensStylesheet(tokens: DesignTokens): string {
  const vars = designTokensToCssVars(tokens);
  const varLines = Object.entries(vars)
    .map(([k, v]) => `  ${k}: ${v};`)
    .join("\n");
  const borderRule =
    tokens.theme === "brutalist"
      ? "box-shadow: 4px 4px 0px var(--awb-border); border: 2px solid var(--awb-border);"
      : "box-shadow: 0 10px 30px -12px rgba(2, 6, 23, 0.32); border: 1px solid var(--awb-border);";

  return `:root {\n${varLines}\n  color-scheme: ${vars["--awb-color-scheme"]};\n}\n
body {
  background-color: var(--awb-bg);
  color: var(--awb-text);
  font-family: var(--awb-font-body), system-ui, -apple-system, sans-serif;
  margin: 0;
}
h1, h2, h3, h4 {
  font-family: var(--awb-font-heading), system-ui, sans-serif;
}
.awb-card, .awb-surface-card {
  background-color: var(--awb-surface);
  color: var(--awb-text);
  border-radius: var(--awb-radius);
  ${borderRule}
}
.awb-btn-primary {
  background-color: var(--awb-primary);
  color: #ffffff;
  border-radius: var(--awb-radius);
}
.awb-badge-accent, .awb-badge, .awb-tag {
  background-color: color-mix(in srgb, var(--awb-accent) 16%, transparent);
  color: var(--awb-accent);
  border: 1px solid color-mix(in srgb, var(--awb-accent) 40%, transparent);
  border-radius: var(--awb-radius);
}
`;
}
