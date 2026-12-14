import { useEffect, useRef, useState } from "react";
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

function StyleSwatch({
  style,
  sizeClass = "h-3.5 w-3.5",
}: {
  style?: CustomStyleTheme;
  sizeClass?: string;
}) {
  const bg = style?.background_color ?? "#ffffff";
  const primary = style?.primary_color ?? "#111111";
  return (
    <svg
      viewBox="0 0 16 16"
      aria-hidden="true"
      className={`${sizeClass} shrink-0 overflow-visible`}
    >
      <circle cx="8" cy="8" r="6.75" fill={bg} />
      <path
        d="M 12.773 3.227 A 6.75 6.75 0 0 1 3.227 12.773 Z"
        fill={primary}
      />
      <circle
        cx="8"
        cy="8"
        r="6.75"
        fill="none"
        stroke="currentColor"
        strokeOpacity="0.22"
        strokeWidth="1.2"
      />
    </svg>
  );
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
  const [popoverOpen, setPopoverOpen] = useState(false);
  const popoverRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    if (!popoverOpen) return;
    const onDocClick = (event: MouseEvent) => {
      if (
        popoverRef.current &&
        !popoverRef.current.contains(event.target as Node)
      ) {
        setPopoverOpen(false);
      }
    };
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setPopoverOpen(false);
      }
    };
    document.addEventListener("mousedown", onDocClick);
    document.addEventListener("keydown", onKeyDown);
    return () => {
      document.removeEventListener("mousedown", onDocClick);
      document.removeEventListener("keydown", onKeyDown);
    };
  }, [popoverOpen]);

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
      className="inline-flex items-center gap-1 rounded-full border border-awb-border bg-awb-surface p-0.5"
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
            className={`rounded-full px-2 py-1 text-[11px] font-bold uppercase transition sm:px-2.5 ${
              isSelected
                ? "shadow-sm"
                : "bg-transparent text-awb-muted hover:text-awb-text"
            }`}
            style={
              isSelected
                ? {
                    backgroundColor: "var(--awb-active-bg)",
                    color: "var(--awb-active-text)",
                  }
                : undefined
            }
          >
            {loc}
          </button>
        );
      })}
    </div>
  ) : null;

  const activeStyle =
    styles.find((s) => s.style_id === activeStyleId) ?? styles[0];

  if (compact) {
    return (
      <div className="inline-flex items-center gap-1.5">
        {showThemes && (
          <div ref={popoverRef} className="relative">
            <button
              type="button"
              aria-expanded={popoverOpen}
              aria-haspopup="menu"
              aria-label={`${t(spec, locale, "theme_label")}: ${activeStyle?.name ?? ""}`}
              onClick={() => setPopoverOpen((prev) => !prev)}
              className="inline-flex items-center gap-1.5 rounded-full border border-awb-border bg-awb-surface px-2 py-1 text-xs font-semibold text-awb-text transition hover:opacity-85 sm:px-2.5"
            >
              <span className="hidden sm:inline">{t(spec, locale, "theme_label")}</span>
              <StyleSwatch style={activeStyle} sizeClass="h-3.5 w-3.5" />
              <span aria-hidden="true" className="text-[10px] text-awb-muted">
                {popoverOpen ? "▴" : "▾"}
              </span>
            </button>

            {popoverOpen && (
              <div
                role="menu"
                aria-label={t(spec, locale, "theme_label")}
                className="absolute right-0 top-full z-40 mt-2 w-56 max-w-[calc(100vw-1.5rem)] rounded-2xl border border-awb-border bg-awb-bg p-2 text-awb-text shadow-2xl"
              >
                <p className="px-2.5 py-1 text-[10px] font-bold uppercase tracking-wider text-awb-muted">
                  {t(spec, locale, "theme_label")}
                </p>
                <div className="awb-thin-scroll max-h-[min(22rem,70vh)] space-y-0.5 overflow-y-auto overscroll-contain">
                  {styles.map((styleItem) => {
                    const isSelected = activeStyleId === styleItem.style_id;
                    return (
                      <button
                        key={styleItem.style_id}
                        type="button"
                        role="menuitemradio"
                        aria-checked={isSelected}
                        onClick={() => {
                          onStyleChange(styleItem.style_id);
                          setPopoverOpen(false);
                        }}
                        className={`flex w-full items-center justify-between gap-2 rounded-xl px-2.5 py-1.5 text-left text-xs transition ${
                          isSelected
                            ? "font-semibold"
                            : "text-awb-text hover:bg-awb-surface"
                        }`}
                        style={
                          isSelected
                            ? {
                                backgroundColor: "var(--awb-active-bg)",
                                color: "var(--awb-active-text)",
                              }
                            : undefined
                        }
                        title={styleItem.description || styleItem.name}
                      >
                        <span className="flex items-center gap-2 truncate">
                          <StyleSwatch style={styleItem} sizeClass="h-3.5 w-3.5" />
                          <span className="truncate">{styleItem.name}</span>
                        </span>
                        {isSelected && <span aria-hidden="true">✓</span>}
                      </button>
                    );
                  })}
                </div>
              </div>
            )}
          </div>
        )}
        {localeButtons}
      </div>
    );
  }

  if (!showThemes) {
    return localeButtons;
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
              <StyleSwatch style={styleItem} sizeClass="h-3 w-3" />
              <span>{styleItem.name}</span>
            </button>
          );
        })}
      </div>

      {localeButtons}
    </div>
  );
}
