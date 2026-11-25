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
}

export function ThemeLocaleToolbar({
  spec,
  styles,
  activeStyleId,
  locale,
  onStyleChange,
  onLocaleChange,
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

  return (
    <div className="refero-surface-card mb-8 flex flex-wrap items-center justify-between gap-4 p-4">
      {showThemes ? (
        <div
          className="flex flex-wrap items-center gap-2"
          role="group"
          aria-label={t(spec, locale, "theme_label")}
        >
          <span className="text-xs font-semibold uppercase tracking-wider text-refero-muted">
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
                    ? "refero-pill-active font-semibold shadow-sm"
                    : "border-refero-border bg-transparent text-refero-text hover:opacity-85"
                }`}
                style={
                  isSelected
                    ? {
                        backgroundColor: "var(--refero-active-bg)",
                        color: "var(--refero-active-text)",
                        borderColor: "var(--refero-active-bg)",
                        borderRadius: "var(--refero-radius)",
                      }
                    : { borderRadius: "var(--refero-radius)" }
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
      ) : (
        <div />
      )}

      {showLocales && (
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
                    ? "refero-pill-active shadow-sm"
                    : "border-refero-border bg-transparent text-refero-text hover:opacity-85"
                }`}
                style={
                  isSelected
                    ? {
                        backgroundColor: "var(--refero-active-bg)",
                        color: "var(--refero-active-text)",
                        borderColor: "var(--refero-active-bg)",
                        borderRadius: "var(--refero-radius)",
                      }
                    : { borderRadius: "var(--refero-radius)" }
                }
              >
                {loc}
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
