import { useMemo, useState } from "react";
import type {
  ComponentSpec,
  LocaleCode,
  SiteSpec,
  StyleTheme,
} from "../../types/openapi.ts";
import { pickLocalizedText, t } from "../../lib/i18n.ts";
import {
  designTokensToCssVars,
  resolveDesignTokens,
} from "../../lib/styles-refero.ts";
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
  apiBaseUrl: string;
  cdnBaseUrl?: string;
}

export function SiteExperience({
  spec,
  initialCollections,
  initialLocale,
  apiBaseUrl,
  cdnBaseUrl,
}: SiteExperienceProps) {
  const [activeTheme, setActiveTheme] = useState<StyleTheme>(
    spec.design_tokens.theme,
  );
  const [locale, setLocale] = useState<LocaleCode>(initialLocale);

  const activeTokens = useMemo(
    () => resolveDesignTokens(spec.design_tokens, activeTheme),
    [spec.design_tokens, activeTheme],
  );
  const cssVars = useMemo(
    () => designTokensToCssVars(activeTokens),
    [activeTokens],
  );

  const activePage = spec.pages[0];
  const pageTitle = activePage
    ? pickLocalizedText(activePage.title_i18n, locale, spec.subdomain)
    : spec.subdomain;
  const pageDesc = activePage
    ? pickLocalizedText(activePage.meta_description_i18n, locale, "")
    : "";

  const bindingById = useMemo(() => {
    const map = new Map(spec.inference_bindings.map((b) => [b.binding_id, b]));
    return map;
  }, [spec.inference_bindings]);

  const renderComponent = (comp: ComponentSpec) => {
    const compTitle = String(
      comp.props[`title_${locale}`] ??
        comp.props.title_es ??
        comp.props.title_en ??
        comp.component_kind,
    );
    const binding = bindingById.get(comp.binding_id);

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

    if (comp.component_kind === "MediaGalleryIsland") {
      return (
        <MediaGalleryIsland
          key={comp.component_id}
          spec={spec}
          assets={spec.media_catalogue}
          locale={locale}
          cdnBaseUrl={cdnBaseUrl}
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
          apiBaseUrl={apiBaseUrl}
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
          binding={binding}
          sampleInput={sampleInput}
          apiBaseUrl={apiBaseUrl}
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
        binding={binding}
        apiBaseUrl={apiBaseUrl}
      />
    );
  };

  const hasDedicatedMediaSection = (activePage?.sections ?? []).some((s) =>
    s.components.some((c) => c.component_kind === "MediaGalleryIsland"),
  );

  return (
    <div
      data-refero-theme={activeTheme}
      style={cssVars as React.CSSProperties}
      className="min-h-screen bg-refero-bg text-refero-text transition-colors duration-200"
    >
      <div className="mx-auto max-w-6xl px-4 py-8 sm:px-6 lg:px-8">
        <header className="mb-6 flex flex-wrap items-start justify-between gap-4">
          <div className="space-y-2">
            <div className="flex flex-wrap items-center gap-2">
              <span className="refero-badge-accent px-2.5 py-0.5 text-xs font-semibold">
                {spec.subdomain}.tudominio.com · v{spec.version}
              </span>
              <span className="text-xs text-refero-muted">
                {t(spec, locale, "data_plane_isolated")}
              </span>
            </div>
            <h1 className="text-3xl font-bold tracking-tight sm:text-4xl">
              {pageTitle}
            </h1>
            {pageDesc && (
              <p className="max-w-3xl text-sm text-refero-muted sm:text-base">
                {pageDesc}
              </p>
            )}
          </div>
          <a
            href="/"
            className="border border-refero-border px-3 py-1.5 text-xs font-medium text-refero-muted hover:text-refero-text"
            style={{ borderRadius: "var(--refero-radius)" }}
          >
            ← Multisite Hub
          </a>
        </header>

        <ThemeLocaleToolbar
          spec={spec}
          activeTheme={activeTheme}
          locale={locale}
          collections={initialCollections}
          apiBaseUrl={apiBaseUrl}
          onThemeChange={setActiveTheme}
          onLocaleChange={setLocale}
        />

        <main className="space-y-10">
          {(activePage?.sections ?? [])
            .slice()
            .sort((a, b) => a.order - b.order)
            .map((section) => (
              <section key={section.section_id} className="space-y-4">
                <h2 className="text-xl font-bold sm:text-2xl">
                  {pickLocalizedText(
                    section.title_i18n,
                    locale,
                    section.section_id,
                  )}
                </h2>
                <div className="space-y-4">
                  {section.components.map((comp) => renderComponent(comp))}
                </div>
              </section>
            ))}

          {!hasDedicatedMediaSection && (
            <MediaGalleryIsland
              spec={spec}
              assets={spec.media_catalogue}
              locale={locale}
              cdnBaseUrl={cdnBaseUrl}
            />
          )}
        </main>
      </div>
    </div>
  );
}
