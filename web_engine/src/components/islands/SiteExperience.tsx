import { type CSSProperties, useEffect, useMemo, useState } from "react";
import type {
  ComponentSpec,
  LocaleCode,
  PageBlockSpec,
  SiteSpec,
} from "../../types/openapi.ts";
import { pickLocalizedText } from "../../lib/i18n.ts";
import {
  buildGoogleFontsHref,
  designTokensToCssVars,
  getSelectableStyles,
  resolveStyleById,
} from "../../lib/design-tokens.ts";
import { CatalogIsland } from "./CatalogIsland.tsx";
import { FilterableCardGrid } from "./FilterableCardGrid.tsx";
import { MediaGalleryIsland } from "./MediaGalleryIsland.tsx";
import { RagSynthesisBox } from "./RagSynthesisBox.tsx";
import { SandboxIframeBlock } from "./SandboxIframeBlock.tsx";
import { SemaphoreEvaluator } from "./SemaphoreEvaluator.tsx";
import { ThemeLocaleToolbar } from "./ThemeLocaleToolbar.tsx";

export interface SiteExperienceProps {
  spec: SiteSpec;
  initialCollections: Record<string, Record<string, unknown>[]>;
  initialLocale: LocaleCode;
}

export function SiteExperience({
  spec,
  initialCollections,
  initialLocale,
}: SiteExperienceProps) {
  const selectableStyles = useMemo(() => getSelectableStyles(spec), [spec]);
  const [activeStyleId, setActiveStyleId] = useState<string>(
    spec.design_tokens.style_id ?? spec.design_tokens.theme,
  );
  const [locale, setLocale] = useState<LocaleCode>(initialLocale);

  const activeTokens = useMemo(
    () =>
      resolveStyleById(
        spec.design_tokens,
        selectableStyles,
        activeStyleId,
      ),
    [spec.design_tokens, selectableStyles, activeStyleId],
  );
  const cssVars = useMemo(
    () => designTokensToCssVars(activeTokens),
    [activeTokens],
  );

  useEffect(() => {
    if (typeof document === "undefined") return;
    const href = buildGoogleFontsHref(
      activeTokens.font_heading,
      activeTokens.font_body,
    );
    const existing = document.getElementById(
      "awb-google-fonts",
    ) as HTMLLinkElement | null;
    if (!href) {
      return;
    }
    if (existing) {
      if (existing.getAttribute("href") !== href) {
        existing.setAttribute("href", href);
      }
      return;
    }
    const link = document.createElement("link");
    link.id = "awb-google-fonts";
    link.rel = "stylesheet";
    link.href = href;
    document.head.appendChild(link);
  }, [activeTokens.font_heading, activeTokens.font_body]);

  const activePage = spec.pages[0];
  const pageTitle = activePage
    ? pickLocalizedText(activePage.title_i18n, locale, spec.subdomain)
    : spec.subdomain;
  const pageDesc = activePage
    ? pickLocalizedText(activePage.meta_description_i18n, locale, "")
    : "";

  const bindingById = useMemo(() => {
    return new Map(spec.inference_bindings.map((b) => [b.binding_id, b]));
  }, [spec.inference_bindings]);

  const renderComponent = (comp: ComponentSpec) => {
    const compTitle = String(
      comp.props[`title_${locale}`] ??
        comp.props.title ??
        comp.props.title_es ??
        comp.props.title_en ??
        comp.component_kind,
    );
    const binding = bindingById.get(comp.binding_id);

    if (comp.component_kind === "CatalogIsland") {
      const colName =
        comp.collection_name ??
        (typeof comp.props.collection_name === "string"
          ? comp.props.collection_name
          : "items");
      return (
        <CatalogIsland
          key={comp.component_id}
          siteId={spec.site_id}
          collectionName={colName}
          title={compTitle}
          locale={locale}
          spec={spec}
          items={initialCollections[colName] ?? []}
        />
      );
    }

    if (
      (comp.component_kind === "FilterableCardGrid" ||
        comp.engine_type === "DATABASE_ONLY") &&
      comp.collection_name
    ) {
      return (
        <FilterableCardGrid
          key={comp.component_id}
          siteId={spec.site_id}
          collectionName={comp.collection_name}
          title={compTitle}
          locale={locale}
          spec={spec}
          initialItems={initialCollections[comp.collection_name] ?? []}
        />
      );
    }

    if (
      comp.component_kind === "SemaphoreEvaluator" ||
      comp.engine_type === "DECISION_MODEL"
    ) {
      const sampleInput =
        typeof comp.props[`sample_input_${locale}`] === "string"
          ? String(comp.props[`sample_input_${locale}`])
          : undefined;
      return (
        <SemaphoreEvaluator
          key={comp.component_id}
          siteId={spec.site_id}
          widgetId={comp.widget_id}
          title={compTitle}
          locale={locale}
          spec={spec}
          component={comp}
          binding={binding}
          sampleInput={sampleInput}
        />
      );
    }

    if (comp.component_kind === "MediaGalleryIsland") {
      return (
        <MediaGalleryIsland
          key={comp.component_id}
          spec={spec}
          assets={spec.media_catalogue}
          locale={locale}
        />
      );
    }

    if (comp.sandbox_iframe?.enabled) {
      return (
        <SandboxIframeBlock
          key={comp.component_id}
          title={compTitle}
          config={comp.sandbox_iframe}
          tokens={activeTokens}
          spec={spec}
          locale={locale}
        />
      );
    }

    return (
      <RagSynthesisBox
        key={comp.component_id}
        siteId={spec.site_id}
        widgetId={comp.widget_id}
        title={compTitle}
        locale={locale}
        spec={spec}
        component={comp}
        binding={binding}
      />
    );
  };

  const renderBlock = (block: PageBlockSpec) => {
    if (block.kind === "free_html") {
      const rawHtml = pickLocalizedText(
        block.html_i18n,
        locale,
        block.html_i18n[spec.default_locale] ?? "",
      );
      if (!rawHtml.trim()) return null;
      return (
        <section
          key={block.block_id}
          data-awb-block={block.block_id}
          className="space-y-4"
        >
          {block.scoped_css.trim().length > 0 && (
            <style>{block.scoped_css}</style>
          )}
          <div dangerouslySetInnerHTML={{ __html: rawHtml }} />
        </section>
      );
    }

    if (block.kind === "special_slot" && block.component) {
      return (
        <div
          key={block.block_id}
          data-awb-slot={block.slot_section_id ?? block.block_id}
        >
          {renderComponent(block.component)}
        </div>
      );
    }

    if (block.kind === "sandbox_iframe" && block.sandbox_iframe?.enabled) {
      return (
        <SandboxIframeBlock
          key={block.block_id}
          title={block.block_id}
          config={block.sandbox_iframe}
          tokens={activeTokens}
          spec={spec}
          locale={locale}
        />
      );
    }

    return null;
  };

  const blocks = [...(activePage?.blocks ?? [])].sort(
    (a, b) => a.order - b.order,
  );
  const legacySections = [...(activePage?.sections ?? [])].sort(
    (a, b) => a.order - b.order,
  );

  const showThemes =
    spec.show_theme_selector === true && selectableStyles.length > 0;
  const effectiveLocales =
    spec.supported_locales.length > 0
      ? spec.supported_locales
      : (["es", "en"] as LocaleCode[]);
  const showLocales = effectiveLocales.length > 1;

  return (
    <div
      data-awb-theme={activeTokens.theme}
      data-style-id={activeTokens.style_id ?? activeTokens.theme}
      style={cssVars as CSSProperties}
      className="min-h-screen bg-awb-bg text-awb-text transition-colors duration-200"
    >
      <div className="mx-auto max-w-6xl px-4 py-8 sm:px-6 lg:px-8">
        {blocks.length === 0 ? (
          <header className="mb-8 space-y-4">
            <div className="flex flex-wrap items-start justify-between gap-4">
              <div className="min-w-0 flex-1 space-y-2">
                <h1 className="font-heading text-3xl font-bold tracking-tight sm:text-4xl">
                  {pageTitle}
                </h1>
                {pageDesc && (
                  <p className="max-w-3xl text-sm text-awb-muted sm:text-base">
                    {pageDesc}
                  </p>
                )}
              </div>
              {!showThemes && showLocales && (
                <ThemeLocaleToolbar
                  spec={spec}
                  styles={selectableStyles}
                  activeStyleId={activeStyleId}
                  locale={locale}
                  onStyleChange={setActiveStyleId}
                  onLocaleChange={setLocale}
                  compact
                />
              )}
            </div>

            {legacySections.length > 1 && (
              <nav
                aria-label="Sections"
                className="flex flex-wrap items-center gap-2 pt-1"
              >
                {legacySections.map((section) => (
                  <a
                    key={section.section_id}
                    href={`#${section.section_id}`}
                    className="border border-awb-border px-3 py-1 text-xs font-medium text-awb-text transition hover:opacity-80"
                    style={{ borderRadius: "var(--awb-radius)" }}
                  >
                    {pickLocalizedText(
                      section.title_i18n,
                      locale,
                      section.section_id,
                    )}
                  </a>
                ))}
              </nav>
            )}
          </header>
        ) : (
          !showThemes &&
          showLocales && (
            <div className="mb-4 flex justify-end">
              <ThemeLocaleToolbar
                spec={spec}
                styles={selectableStyles}
                activeStyleId={activeStyleId}
                locale={locale}
                onStyleChange={setActiveStyleId}
                onLocaleChange={setLocale}
                compact
              />
            </div>
          )
        )}

        {showThemes && (
          <ThemeLocaleToolbar
            spec={spec}
            styles={selectableStyles}
            activeStyleId={activeStyleId}
            locale={locale}
            onStyleChange={setActiveStyleId}
            onLocaleChange={setLocale}
          />
        )}

        <main className="space-y-10">
          {blocks.length > 0
            ? blocks.map((blk) => renderBlock(blk))
            : legacySections.map((section) => {
                const secTitle = pickLocalizedText(
                  section.title_i18n,
                  locale,
                  section.section_id,
                );
                return (
                  <section
                    key={section.section_id}
                    id={section.section_id}
                    className="space-y-4"
                  >
                    <div className="border-b border-awb-border pb-2">
                      <h2 className="font-heading text-2xl font-semibold">
                        {secTitle}
                      </h2>
                    </div>
                    <div className="space-y-6">
                      {section.components.map((comp) => renderComponent(comp))}
                    </div>
                  </section>
                );
              })}
        </main>
      </div>
    </div>
  );
}
