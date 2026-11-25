import { type CSSProperties, useEffect, useMemo, useState } from "react";
import type {
  ComponentSpec,
  LocaleCode,
  SiteSpec,
} from "../../types/openapi.ts";
import { pickLocalizedText } from "../../lib/i18n.ts";
import {
  designTokensToCssVars,
  getSelectableStyles,
  resolveDesignTokens,
} from "../../lib/styles-refero.ts";
import { FilterableCardGrid } from "./FilterableCardGrid.tsx";
import { HybridSectionRenderer } from "./HybridSectionRenderer.tsx";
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
  const initialStyleId =
    spec.design_tokens.style_id ?? spec.design_tokens.theme;

  const [activeStyleId, setActiveStyleId] = useState<string>(initialStyleId);
  const [locale, setLocale] = useState<LocaleCode>(initialLocale);

  const activeTokens = useMemo(
    () =>
      resolveDesignTokens(spec.design_tokens, activeStyleId, selectableStyles),
    [spec.design_tokens, activeStyleId, selectableStyles],
  );
  const cssVars = useMemo(
    () => designTokensToCssVars(activeTokens),
    [activeTokens],
  );

  useEffect(() => {
    if (typeof document === "undefined") return;
    const root = document.documentElement;
    root.lang = locale;
    root.setAttribute("data-refero-theme", activeTokens.theme);
    root.setAttribute(
      "data-style-id",
      activeTokens.style_id ?? activeTokens.theme,
    );
    for (const [k, v] of Object.entries(cssVars)) {
      root.style.setProperty(k, v);
    }
  }, [activeTokens, cssVars, locale]);

  const activePage = spec.pages[0];
  const pageTitle = activePage
    ? pickLocalizedText(activePage.title_i18n, locale, spec.subdomain)
    : spec.subdomain;
  const pageDesc = activePage
    ? pickLocalizedText(activePage.meta_description_i18n, locale, "")
    : "";

  const heroHeadline =
    spec.i18n_dictionary?.[locale]?.hero_headline?.trim() || pageTitle;
  const heroSubtitle =
    spec.i18n_dictionary?.[locale]?.hero_subtitle?.trim() || pageDesc;

  const bindingById = useMemo(() => {
    return new Map(spec.inference_bindings.map((b) => [b.binding_id, b]));
  }, [spec.inference_bindings]);

  const sortedSections = useMemo(
    () =>
      (activePage?.sections ?? [])
        .slice()
        .sort((a, b) => a.order - b.order),
    [activePage],
  );

  const renderComponent = (comp: ComponentSpec, insideHybrid = false) => {
    const compTitle = String(
      comp.props[`title_${locale}`] ??
        comp.props.title_es ??
        comp.props.title_en ??
        "",
    );
    const binding = bindingById.get(comp.binding_id);

    if (comp.sandbox_iframe?.enabled) {
      return (
        <SandboxIframeBlock
          key={comp.component_id}
          title={compTitle}
          config={comp.sandbox_iframe}
          tokens={activeTokens}
          locale={locale}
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
          showHeading={!insideHybrid}
        />
      );
    }

    if (comp.engine_type === "DATABASE_ONLY" && comp.collection_name) {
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

    if (comp.engine_type === "DECISION_MODEL") {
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

  const hasDedicatedMediaSection = sortedSections.some(
    (s) =>
      s.components.some((c) => c.component_kind === "MediaGalleryIsland") ||
      (s.slot_ids ?? []).includes("media"),
  );

  return (
    <div
      data-refero-theme={activeTokens.theme}
      data-style-id={activeTokens.style_id ?? activeTokens.theme}
      style={cssVars as CSSProperties}
      className="min-h-screen bg-refero-bg text-refero-text transition-colors duration-200"
    >
      <div className="mx-auto max-w-6xl px-4 py-8 sm:px-6 lg:px-8">
        <header className="mb-8 space-y-4">
          <div className="space-y-2">
            <h1 className="text-3xl font-bold tracking-tight sm:text-4xl">
              {heroHeadline}
            </h1>
            {heroSubtitle && (
              <p className="max-w-3xl text-sm text-refero-muted sm:text-base">
                {heroSubtitle}
              </p>
            )}
          </div>

          {sortedSections.length > 1 && (
            <nav
              aria-label="Sections"
              className="flex flex-wrap items-center gap-2 pt-1"
            >
              {sortedSections.map((section) => (
                <a
                  key={section.section_id}
                  href={`#${section.section_id}`}
                  className="border border-refero-border px-3 py-1 text-xs font-medium text-refero-text transition hover:opacity-80"
                  style={{ borderRadius: "var(--refero-radius)" }}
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

        <ThemeLocaleToolbar
          spec={spec}
          styles={selectableStyles}
          activeStyleId={activeStyleId}
          locale={locale}
          onStyleChange={setActiveStyleId}
          onLocaleChange={setLocale}
        />

        <main className="space-y-10">
          {sortedSections.map((section) => {
            const hasHybridTemplate = Boolean(
              (locale === "es"
                ? section.html_template_es
                : section.html_template_en) ??
                section.html_template_es ??
                section.html_template_en,
            );
            if (hasHybridTemplate) {
              return (
                <HybridSectionRenderer
                  key={section.section_id}
                  section={section}
                  locale={locale}
                  renderComponent={(comp) => renderComponent(comp, true)}
                />
              );
            }
            return (
              <section
                key={section.section_id}
                id={section.section_id}
                className="space-y-4"
              >
                <h2 className="text-xl font-bold sm:text-2xl">
                  {pickLocalizedText(
                    section.title_i18n,
                    locale,
                    section.section_id,
                  )}
                </h2>
                <div className="space-y-4">
                  {section.components.map((comp) =>
                    renderComponent(comp, false),
                  )}
                </div>
              </section>
            );
          })}

          {!hasDedicatedMediaSection && spec.media_catalogue.length > 0 && (
            <section id="sec-media" className="space-y-4">
              <MediaGalleryIsland
                spec={spec}
                assets={spec.media_catalogue}
                locale={locale}
              />
            </section>
          )}
        </main>
      </div>
    </div>
  );
}
