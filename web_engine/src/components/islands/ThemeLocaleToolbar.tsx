import type {
  CustomStyleTheme,
  LocaleCode,
  SiteSpec,
} from "../../types/openapi.ts";
import { t } from "../../lib/i18n.ts";

export interface ThemeLocaleToolbarProps {
  spec: SiteSpec;
  styles: CustomStyleTheme[];
  activeStyleId: string;
  locale: LocaleCode;
  onStyleChange: (styleId: string) => void;
  onLocaleChange: (locale: LocaleCode) => void;
  compact?: boolean;
}

export function ThemeLocaleToolbar({
  spec,
  styles,
  activeStyleId,
  locale,
  onStyleChange,
  onLocaleChange,
  compact = false,
}: ThemeLocaleToolbarProps) {
  const locales =
    spec.supported_locales.length > 0
      ? spec.supported_locales
      : (["es", "en"] as LocaleCode[]);
  const showThemes = spec.show_theme_selector === true && styles.length > 0;
  const showLocales = locales.length > 1;

  if (!showThemes && !showLocales) {
    return null;
  }

  const localeButtons = showLocales ? (
    <div
      className="flex items-center gap-1.5"
      role="group"
      aria-label={t(spec, locale, "locale_label")}
    >
      {locales.map((loc) => {
        const isSelected = locale === loc;
        return (
          <button
            key={loc}
            type="button"
            aria-pressed={isSelected}
            onClick={() => onLocaleChange(loc)}
            className={`border px-3 py-1 text-xs font-bold uppercase transition ${
              isSelected
                ? "awb-pill-active shadow-sm"
                : "border-awb-border bg-transparent text-awb-text hover:opacity-85"
            }`}
            style={
              isSelected
                ? {
                    backgroundColor: "var(--awb-active-bg)",
                    color: "var(--awb-active-text)",
                    borderColor: "var(--awb-active-bg)",
                    borderRadius: "var(--awb-radius)",
                  }
                : { borderRadius: "var(--awb-radius)" }
            }
          >
            {loc}
          </button>
        );
      })}
    </div>
  ) : null;

  if (!showThemes && showLocales) {
    const compactPill = (
      <div className="awb-surface-card inline-flex shrink-0 items-center gap-1.5 px-2.5 py-1.5">
        {localeButtons}
      </div>
    );
    if (compact) {
      return compactPill;
    }
    return <div className="mb-6 flex justify-end">{compactPill}</div>;
  }

  return (
    <div className="awb-surface-card mb-8 flex flex-wrap items-center justify-between gap-4 p-4">
      <div
        className="flex flex-wrap items-center gap-2"
        role="group"
        aria-label={t(spec, locale, "theme_label")}
      >
        <span className="text-xs font-semibold uppercase tracking-wider text-awb-muted">
          {t(spec, locale, "theme_label")}:
        </span>
        {styles.map((styleItem) => {
          const isSelected = activeStyleId === styleItem.style_id;
          return (
            <button
              key={styleItem.style_id}
              type="button"
              aria-pressed={isSelected}
              onClick={() => onStyleChange(styleItem.style_id)}
              className={`inline-flex items-center gap-1.5 border px-3 py-1.5 text-xs font-medium transition ${
                isSelected
                  ? "awb-pill-active font-semibold shadow-sm"
                  : "border-awb-border bg-transparent text-awb-text hover:opacity-85"
              }`}
              style={
                isSelected
                  ? {
                      backgroundColor: "var(--awb-active-bg)",
                      color: "var(--awb-active-text)",
                      borderColor: "var(--awb-active-bg)",
                      borderRadius: "var(--awb-radius)",
                    }
                  : { borderRadius: "var(--awb-radius)" }
              }
              title={styleItem.description || styleItem.name}
            >
              <span
                aria-hidden="true"
                className="inline-block h-2.5 w-2.5 rounded-full border border-white/30"
                style={{ backgroundColor: styleItem.primary_color }}
              />
              <span>{styleItem.name}</span>
            </button>
          );
        })}
      </div>

      {localeButtons}
    </div>
  );
}
