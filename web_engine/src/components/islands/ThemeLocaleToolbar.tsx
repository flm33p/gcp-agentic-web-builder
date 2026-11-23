import type {
  LocaleCode,
  SiteSpec,
  StyleTheme,
} from "../../types/openapi.ts";
import { t } from "../../lib/i18n.ts";
import { ALL_STYLE_THEMES, STYLES_REFERO_PRESETS } from "../../lib/styles-refero.ts";

export interface ThemeLocaleToolbarProps {
  spec: SiteSpec;
  activeTheme: StyleTheme;
  locale: LocaleCode;
  onThemeChange: (theme: StyleTheme) => void;
  onLocaleChange: (locale: LocaleCode) => void;
}

export function ThemeLocaleToolbar({
  spec,
  activeTheme,
  locale,
  onThemeChange,
  onLocaleChange,
}: ThemeLocaleToolbarProps) {
  return (
    <div className="refero-surface-card mb-8 flex flex-wrap items-center justify-between gap-4 p-4">
      <div className="flex flex-wrap items-center gap-2">
        <span className="text-xs font-semibold uppercase tracking-wider text-refero-muted">
          {t(spec, locale, "theme_label")}:
        </span>
        {ALL_STYLE_THEMES.map((theme) => {
          const preset = STYLES_REFERO_PRESETS[theme];
          const isSelected = activeTheme === theme;
          return (
            <button
              key={theme}
              type="button"
              aria-pressed={isSelected}
              onClick={() => onThemeChange(theme)}
              className={`px-3 py-1.5 text-xs font-medium transition ${
                isSelected
                  ? "bg-refero-primary text-white"
                  : "border border-refero-border text-refero-text hover:opacity-80"
              }`}
              style={{ borderRadius: "var(--refero-radius)" }}
              title={locale === "es" ? preset.descriptionEs : preset.descriptionEn}
            >
              {preset.label}
            </button>
          );
        })}
      </div>

      <div className="flex flex-wrap items-center gap-3">
        <div
          className="flex items-center gap-1"
          role="group"
          aria-label={t(spec, locale, "locale_label")}
        >
          {(spec.supported_locales.length > 0
            ? spec.supported_locales
            : (["es", "en"] as LocaleCode[])
          ).map((loc) => (
            <button
              key={loc}
              type="button"
              aria-pressed={locale === loc}
              onClick={() => onLocaleChange(loc)}
              className={`px-2.5 py-1 text-xs font-bold uppercase ${
                locale === loc
                  ? "bg-refero-accent text-slate-950"
                  : "border border-refero-border text-refero-muted hover:text-refero-text"
              }`}
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              {loc}
            </button>
          ))}
        </div>
      </div>
    </div>
  );
}
