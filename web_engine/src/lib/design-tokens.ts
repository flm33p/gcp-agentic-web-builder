import type {
  ColorSchemeMode,
  CustomStyleTheme,
  DesignTokens,
  SiteSpec,
  StyleTheme,
} from "../types/openapi.ts";

export interface DesignThemePreset {
  theme: StyleTheme;
  style_id: string;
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
  active_bg_color: string;
  active_text_color: string;
  font_heading: string;
  font_body: string;
  border_radius_px: number;
  color_scheme: ColorSchemeMode;
}

export const DESIGN_THEME_PRESETS: Record<StyleTheme, DesignThemePreset> = {
  minimal: {
    theme: "minimal",
    style_id: "minimal",
    label: "Minimal Editorial",
    descriptionEs: "Claro limpio editorial",
    descriptionEn: "Clean light studio",
    primary_color: "#18181B",
    accent_color: "#2563EB",
    background_color: "#FFFFFF",
    surface_color: "#F4F4F5",
    text_color: "#09090B",
    muted_color: "#52525B",
    border_color: "#E4E4E7",
    active_bg_color: "#18181B",
    active_text_color: "#FFFFFF",
    font_heading: "Plus Jakarta Sans",
    font_body: "Inter",
    border_radius_px: 8,
    color_scheme: "light",
  },
  terminal: {
    theme: "terminal",
    style_id: "terminal",
    label: "Terminal Phosphor",
    descriptionEs: "Monoespaciado fósforo verde",
    descriptionEn: "Neon green monospace",
    primary_color: "#22C55E",
    accent_color: "#10B981",
    background_color: "#09090B",
    surface_color: "#18181B",
    text_color: "#E4E4E7",
    muted_color: "#A1A1AA",
    border_color: "rgba(34, 197, 94, 0.34)",
    active_bg_color: "#22C55E",
    active_text_color: "#09090B",
    font_heading: "JetBrains Mono",
    font_body: "JetBrains Mono",
    border_radius_px: 4,
    color_scheme: "dark",
  },
  bento: {
    theme: "bento",
    style_id: "bento",
    label: "Bento Studio",
    descriptionEs: "Tarjetas modulares en grid",
    descriptionEn: "Modular bento grid",
    primary_color: "#2563EB",
    accent_color: "#10B981",
    background_color: "#0B0F19",
    surface_color: "#111827",
    text_color: "#F8FAFC",
    muted_color: "#94A3B8",
    border_color: "rgba(148, 163, 184, 0.22)",
    active_bg_color: "#2563EB",
    active_text_color: "#FFFFFF",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 16,
    color_scheme: "dark",
  },
  brutalist: {
    theme: "brutalist",
    style_id: "brutalist",
    label: "Brutalist Poster",
    descriptionEs: "Alto contraste geométrico",
    descriptionEn: "High-contrast geometric",
    primary_color: "#B91C1C",
    accent_color: "#CA8A04",
    background_color: "#FFFBEB",
    surface_color: "#FEF3C7",
    text_color: "#111827",
    muted_color: "#374151",
    border_color: "#111827",
    active_bg_color: "#111827",
    active_text_color: "#FFFBEB",
    font_heading: "Space Grotesk",
    font_body: "Inter",
    border_radius_px: 0,
    color_scheme: "light",
  },
  obsidian: {
    theme: "obsidian",
    style_id: "obsidian",
    label: "Obsidian Studio",
    descriptionEs: "Estudio oscuro ejecutivo",
    descriptionEn: "Deep dark studio",
    primary_color: "#635BFF",
    accent_color: "#10B981",
    background_color: "#101319",
    surface_color: "#171B23",
    text_color: "#FAFAFA",
    muted_color: "#A1A1AA",
    border_color: "#27272A",
    active_bg_color: "#635BFF",
    active_text_color: "#FFFFFF",
    font_heading: "Inter",
    font_body: "Inter",
    border_radius_px: 12,
    color_scheme: "dark",
  },
  editorial: {
    theme: "editorial",
    style_id: "editorial",
    label: "Warm Editorial",
    descriptionEs: "Revista serif cálida",
    descriptionEn: "Warm print editorial",
    primary_color: "#9F1239",
    accent_color: "#D97706",
    background_color: "#FAF7F2",
    surface_color: "#FFFFFF",
    text_color: "#1C1917",
    muted_color: "#57534E",
    border_color: "#E7E5E4",
    active_bg_color: "#9F1239",
    active_text_color: "#FFFFFF",
    font_heading: "Georgia",
    font_body: "Source Sans 3",
    border_radius_px: 6,
    color_scheme: "light",
  },
  swiss: {
    theme: "swiss",
    style_id: "swiss",
    label: "Swiss Grid",
    descriptionEs: "Tipografía suiza precisa",
    descriptionEn: "Swiss typographic precision",
    primary_color: "#DC2626",
    accent_color: "#111827",
    background_color: "#F5F5F4",
    surface_color: "#FFFFFF",
    text_color: "#09090B",
    muted_color: "#52525B",
    border_color: "#D4D4D8",
    active_bg_color: "#DC2626",
    active_text_color: "#FFFFFF",
    font_heading: "Helvetica Neue",
    font_body: "Inter",
    border_radius_px: 2,
    color_scheme: "light",
  },
  nordic: {
    theme: "nordic",
    style_id: "nordic",
    label: "Nordic Slate",
    descriptionEs: "Superficies árticas claras",
    descriptionEn: "Arctic crisp slate",
    primary_color: "#0369A1",
    accent_color: "#0F766E",
    background_color: "#F1F5F9",
    surface_color: "#FFFFFF",
    text_color: "#0F172A",
    muted_color: "#475569",
    border_color: "#CBD5E1",
    active_bg_color: "#0369A1",
    active_text_color: "#FFFFFF",
    font_heading: "Manrope",
    font_body: "Inter",
    border_radius_px: 14,
    color_scheme: "light",
  },
  showcase: {
    theme: "showcase",
    style_id: "showcase",
    label: "Editorial Showcase",
    descriptionEs: "Editorial de alto contraste estilo estudio",
    descriptionEn: "High-contrast studio editorial",
    primary_color: "#111111",
    accent_color: "#2563EB",
    background_color: "#FFFFFF",
    surface_color: "#F5F5F5",
    text_color: "#111111",
    muted_color: "#52525B",
    border_color: "rgba(17, 17, 17, 0.10)",
    active_bg_color: "#111111",
    active_text_color: "#FFFFFF",
    font_heading: "Plus Jakarta Sans",
    font_body: "Inter",
    border_radius_px: 20,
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
  "showcase",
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
      style_id: activeTheme,
      style_name: preset.label,
      primary_color: preset.primary_color,
      accent_color: preset.accent_color,
      background_color: preset.background_color,
      surface_color: preset.surface_color,
      text_color: preset.text_color,
      muted_color: preset.muted_color,
      muted_text_color: preset.muted_color,
      border_color: preset.border_color,
      active_bg_color: preset.active_bg_color,
      active_text_color: preset.active_text_color,
      font_heading: preset.font_heading,
      font_body: preset.font_body,
      border_radius_px: preset.border_radius_px,
      color_scheme: preset.color_scheme,
    };
  }
  const muted =
    baseTokens.muted_text_color || baseTokens.muted_color || preset.muted_color;
  const genericBorders = new Set([
    "rgba(15, 23, 42, 0.14)",
    "rgba(148, 163, 184, 0.22)",
  ]);
  const baseStyleId = (baseTokens.style_id ?? activeTheme).trim();
  const resolvedBorder =
    !baseTokens.border_color ||
    (baseStyleId === activeTheme && genericBorders.has(baseTokens.border_color))
      ? preset.border_color
      : baseTokens.border_color;
  return {
    theme: activeTheme,
    style_id: baseTokens.style_id ?? activeTheme,
    style_name: baseTokens.style_name ?? preset.label,
    primary_color: baseTokens.primary_color || preset.primary_color,
    accent_color: baseTokens.accent_color || preset.accent_color,
    background_color: baseTokens.background_color || preset.background_color,
    surface_color: baseTokens.surface_color || preset.surface_color,
    text_color: baseTokens.text_color || preset.text_color,
    muted_color: muted,
    muted_text_color: muted,
    border_color: resolvedBorder,
    active_bg_color: baseTokens.active_bg_color || preset.active_bg_color,
    active_text_color: baseTokens.active_text_color || preset.active_text_color,
    font_heading: baseTokens.font_heading || preset.font_heading,
    font_body: baseTokens.font_body || preset.font_body,
    border_radius_px: baseTokens.border_radius_px ?? preset.border_radius_px,
    color_scheme: baseTokens.color_scheme ?? preset.color_scheme,
    custom_design_md: baseTokens.custom_design_md ?? null,
    custom_css_vars: baseTokens.custom_css_vars ?? {},
  };
}

export function resolveBorderColorForStyle(style: CustomStyleTheme): string {
  const customBorder = style.custom_css_vars?.["--awb-border"]?.trim();
  if (customBorder) {
    return customBorder;
  }
  if (style.is_builtin) {
    const preset = DESIGN_THEME_PRESETS[style.base_preset];
    if (preset?.border_color) {
      return preset.border_color;
    }
  }
  return style.color_scheme === "dark"
    ? "rgba(148, 163, 184, 0.26)"
    : "rgba(15, 23, 42, 0.16)";
}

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
    muted_color: style.muted_text_color,
    muted_text_color: style.muted_text_color,
    border_color: resolveBorderColorForStyle(style),
    active_bg_color: style.active_bg_color,
    active_text_color: style.active_text_color,
    font_heading: style.font_heading,
    font_body: style.font_body,
    border_radius_px: style.border_radius_px,
    color_scheme: style.color_scheme,
    custom_design_md: style.custom_design_md ?? null,
    custom_css_vars: style.custom_css_vars ?? {},
  };
}

export function getSelectableStyles(spec: SiteSpec): CustomStyleTheme[] {
  const byId = new Map<string, CustomStyleTheme>();
  const allowedIds = (spec.selectable_style_ids ?? [])
    .map((id) => id.trim())
    .filter(Boolean);
  const specAvailable = spec.available_styles ?? [];

  if (allowedIds.length > 0) {
    const activeId = (
      spec.design_tokens?.style_id ??
      spec.design_tokens?.theme ??
      ""
    ).trim();
    const allowedSet = new Set(allowedIds);
    if (activeId) {
      allowedSet.add(activeId);
    }
    for (const style of specAvailable) {
      if (allowedSet.has(style.style_id)) {
        byId.set(style.style_id, style);
      }
    }
    for (const theme of ALL_STYLE_THEMES) {
      const preset = DESIGN_THEME_PRESETS[theme];
      if (allowedSet.has(preset.style_id) && !byId.has(preset.style_id)) {
        byId.set(preset.style_id, {
          style_id: preset.style_id,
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
          color_scheme: preset.color_scheme,
        });
      }
    }
    if (byId.size > 0) {
      return Array.from(byId.values());
    }
  }

  for (const theme of ALL_STYLE_THEMES) {
    const preset = DESIGN_THEME_PRESETS[theme];
    byId.set(preset.style_id, {
      style_id: preset.style_id,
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
      color_scheme: preset.color_scheme,
    });
  }
  for (const custom of specAvailable) {
    byId.set(custom.style_id, custom);
  }
  return Array.from(byId.values());
}

export function resolveStyleById(
  baseTokens: DesignTokens,
  availableStyles: CustomStyleTheme[] | undefined,
  styleId: string | null | undefined,
): DesignTokens {
  const cleanId = (styleId ?? "").trim();
  const baseStyleId = (baseTokens.style_id ?? baseTokens.theme ?? "").trim();
  if (!cleanId || cleanId === baseStyleId) {
    return resolveDesignTokens(baseTokens);
  }
  const matchedCustom = (availableStyles ?? []).find(
    (item) => item.style_id === cleanId,
  );
  if (matchedCustom) {
    return customStyleToDesignTokens(matchedCustom);
  }
  if ((ALL_STYLE_THEMES as string[]).includes(cleanId)) {
    return resolveDesignTokens(baseTokens, cleanId as StyleTheme);
  }
  return resolveDesignTokens(baseTokens);
}

/**
 * Convert DesignTokens into `--awb-*` CSS custom properties consumed by Tailwind & semantic `.awb-*` classes.
 */
export function designTokensToCssVars(
  tokens: DesignTokens,
): Record<string, string> {
  const preset = DESIGN_THEME_PRESETS[tokens.theme] ?? DESIGN_THEME_PRESETS.bento;
  const muted = tokens.muted_text_color || tokens.muted_color || preset.muted_color;
  const activeBg =
    tokens.active_bg_color || tokens.primary_color || preset.active_bg_color;
  const activeText = tokens.active_text_color || preset.active_text_color;
  const vars: Record<string, string> = {
    "--awb-primary": tokens.primary_color || preset.primary_color,
    "--awb-accent": tokens.accent_color || preset.accent_color,
    "--awb-bg": tokens.background_color || preset.background_color,
    "--awb-surface": tokens.surface_color || preset.surface_color,
    "--awb-text": tokens.text_color || preset.text_color,
    "--awb-muted": muted,
    "--awb-border": tokens.border_color || preset.border_color,
    "--awb-active-bg": activeBg,
    "--awb-active-text": activeText,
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
.awb-btn-primary, .awb-pill-active {
  background-color: var(--awb-active-bg);
  color: var(--awb-active-text);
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

const SYSTEM_FONTS = new Set([
  "system-ui",
  "-apple-system",
  "blinkmacsystemfont",
  "segoe ui",
  "sans-serif",
  "serif",
  "monospace",
  "ui-sans-serif",
  "ui-serif",
  "ui-monospace",
  "arial",
  "helvetica",
  "georgia",
  "times new roman",
  "courier new",
  "verdana",
  "inherit",
  "initial",
  "unset",
]);

export function buildGoogleFontsHref(
  fontHeading?: string | null,
  fontBody?: string | null,
): string | null {
  const families: string[] = [];
  const seen = new Set<string>();
  for (const raw of [fontHeading, fontBody]) {
    if (!raw || !raw.trim()) continue;
    const primary = raw.split(",")[0].trim().replace(/^['"]+|['"]+$/g, "");
    const lowered = primary.toLowerCase();
    if (!primary || SYSTEM_FONTS.has(lowered) || seen.has(lowered)) continue;
    seen.add(lowered);
    families.push(primary);
  }
  if (families.length === 0) return null;
  const params = families
    .map(
      (family) =>
        `family=${encodeURIComponent(family).replace(/%20/g, "+")}:wght@400;500;600;700;800`,
    )
    .join("&");
  return `https://fonts.googleapis.com/css2?${params}&display=swap`;
}
