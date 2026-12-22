import { type CSSProperties, useEffect, useMemo, useRef, useState } from "react";
import type {
  ComponentSpec,
  LocaleCode,
  PageBlockSpec,
  PublicLegalConfig,
  SiteSpec,
} from "../../types/openapi.ts";
import { sendVisitorEvent } from "../../lib/api-client.ts";
import { pickLocalizedText, t } from "../../lib/i18n.ts";
import {
  designTokensToCssVars,
  getSelectableStyles,
  resolveStyleById,
  resolveSystemStyleId,
} from "../../lib/design-tokens.ts";
import { FilterableCardGrid } from "./FilterableCardGrid.tsx";
import { LegalPrivacyModal } from "./LegalPrivacyModal.tsx";
import { MediaGalleryIsland } from "./MediaGalleryIsland.tsx";
import { RagSynthesisBox } from "./RagSynthesisBox.tsx";
import { SandboxIframeBlock } from "./SandboxIframeBlock.tsx";
import { SemaphoreEvaluator } from "./SemaphoreEvaluator.tsx";
import { ThemeLocaleToolbar } from "./ThemeLocaleToolbar.tsx";
import { useReactBitsEnhancer } from "../reactbits/useReactBitsEnhancer.ts";

export interface SiteExperienceProps {
  spec: SiteSpec;
  initialCollections: Record<string, Record<string, unknown>[]>;
  initialLocale: LocaleCode;
  legal?: PublicLegalConfig | null;
}

export function SiteExperience({
  spec,
  initialCollections,
  initialLocale,
  legal,
}: SiteExperienceProps) {
  const selectableStyles = useMemo(() => getSelectableStyles(spec), [spec]);
  const defaultStyleId = (
    spec.design_tokens.style_id ?? spec.design_tokens.theme
  ).trim();
  const autoSystemEnabled = spec.design_tokens.auto_system_theme !== false;
  const styleStorageKey = `awb:style:${spec.site_id}`;
  const [systemPrefersDark, setSystemPrefersDark] = useState<boolean>(false);
  const [themeSelection, setThemeSelection] = useState<string>(
    autoSystemEnabled ? "system" : defaultStyleId,
  );
  const [locale, setLocale] = useState<LocaleCode>(initialLocale);
  const [scrolledPastHero, setScrolledPastHero] = useState<boolean>(false);
  const [prefillEvaluatorText, setPrefillEvaluatorText] = useState<string>("");
  const [prefillRagPrompt, setPrefillRagPrompt] = useState<string>("");
  const [legalModalOpen, setLegalModalOpen] = useState<boolean>(false);
  const [mobileNavOpen, setMobileNavOpen] = useState<boolean>(false);
  const [copyAnnouncement, setCopyAnnouncement] = useState<string>("");
  const [toastMessage, setToastMessage] = useState<string | null>(null);
  const [toastPaused, setToastPaused] = useState<boolean>(false);
  const [activeDesktopTab, setActiveDesktopTab] = useState<string>("all");
  const pageviewSentRef = useRef<boolean>(false);
  const mainRef = useRef<HTMLElement | null>(null);
  const toastRef = useRef<HTMLDivElement | null>(null);
  const toastTimerRef = useRef<number | null>(null);
  const copyResetTimersRef = useRef<WeakMap<HTMLElement, number>>(new WeakMap());

  useEffect(() => {
    if (typeof window === "undefined") return;
    const mq = window.matchMedia?.("(prefers-color-scheme: dark)");
    if (mq) {
      setSystemPrefersDark(mq.matches);
    }
    try {
      const saved = window.localStorage.getItem(styleStorageKey);
      if (saved && saved !== "system") {
        setThemeSelection(saved);
      } else if (autoSystemEnabled) {
        setThemeSelection("system");
      } else {
        setThemeSelection(defaultStyleId);
      }
    } catch {
      setThemeSelection(autoSystemEnabled ? "system" : defaultStyleId);
    }

    const onMediaChange = (event: MediaQueryListEvent) => {
      setSystemPrefersDark(event.matches);
    };
    const onStorageChange = (event: StorageEvent) => {
      if (event.key !== styleStorageKey) return;
      if (event.newValue && event.newValue !== "system") {
        setThemeSelection(event.newValue);
      } else {
        setThemeSelection(autoSystemEnabled ? "system" : defaultStyleId);
      }
    };

    mq?.addEventListener?.("change", onMediaChange);
    window.addEventListener("storage", onStorageChange);
    return () => {
      mq?.removeEventListener?.("change", onMediaChange);
      window.removeEventListener("storage", onStorageChange);
    };
  }, [styleStorageKey, autoSystemEnabled, defaultStyleId]);

  const isSystemMode = autoSystemEnabled && themeSelection === "system";
  const activeStyleId = useMemo(() => {
    if (isSystemMode) {
      return resolveSystemStyleId(spec, selectableStyles, systemPrefersDark);
    }
    return themeSelection || defaultStyleId;
  }, [isSystemMode, spec, selectableStyles, systemPrefersDark, themeSelection, defaultStyleId]);

  const handleManualStyleChange = (nextStyleId: string) => {
    setThemeSelection(nextStyleId);
    try {
      window.localStorage.setItem(styleStorageKey, nextStyleId);
    } catch {
      // Ignore storage errors when site data is restricted
    }
  };

  const handleSelectSystemMode = () => {
    setThemeSelection("system");
    try {
      window.localStorage.removeItem(styleStorageKey);
    } catch {
      // Ignore storage errors when site data is restricted
    }
  };

  const showToast = (message: string) => {
    setToastMessage(message);
    setCopyAnnouncement(message);
    if (typeof document !== "undefined") {
      const docWithAria = document as Document & {
        ariaNotify?: (text: string, opts?: { priority?: string }) => void;
      };
      if (typeof docWithAria.ariaNotify === "function") {
        try {
          docWithAria.ariaNotify(message);
        } catch {
          // Fallback live region already receives copyAnnouncement
        }
      }
    }
  };

  const dismissToast = () => {
    if (toastTimerRef.current !== null && typeof window !== "undefined") {
      window.clearTimeout(toastTimerRef.current);
      toastTimerRef.current = null;
    }
    const el = toastRef.current as (HTMLDivElement & { hidePopover?: () => void }) | null;
    if (el && typeof el.hidePopover === "function") {
      try {
        if (el.matches(":popover-open")) {
          el.hidePopover();
        }
      } catch {
        // Ignore if popover was already closed
      }
    }
    setToastMessage(null);
  };

  useEffect(() => {
    if (!toastMessage || typeof window === "undefined") return;
    const el = toastRef.current as (HTMLDivElement & { showPopover?: () => void }) | null;
    if (el && typeof el.showPopover === "function" && Object.hasOwn(HTMLElement.prototype, "popover")) {
      try {
        if (!el.matches(":popover-open")) {
          el.showPopover();
        }
      } catch {
        // Fallback fixed styling still keeps toast visible
      }
    }
    if (toastPaused) return;
    toastTimerRef.current = window.setTimeout(() => {
      dismissToast();
    }, 2800);
    return () => {
      if (toastTimerRef.current !== null) {
        window.clearTimeout(toastTimerRef.current);
        toastTimerRef.current = null;
      }
    };
  }, [toastMessage, toastPaused]);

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
  const appliedRootVarsRef = useRef<string[]>([]);

  useEffect(() => {
    if (typeof document === "undefined") return;
    const root = document.documentElement;
    const resolvedScheme = activeTokens.color_scheme ?? "dark";
    root.dataset.awbTheme = activeTokens.theme;
    root.dataset.awbColorScheme = resolvedScheme;
    root.lang = locale;
    const schemeMeta = document.querySelector('meta[name="color-scheme"]');
    if (schemeMeta) {
      schemeMeta.setAttribute(
        "content",
        isSystemMode ? "light dark" : resolvedScheme,
      );
    }
    const themeColorMeta = document.querySelector('meta[name="theme-color"]');
    if (themeColorMeta && activeTokens.background_color) {
      themeColorMeta.setAttribute("content", activeTokens.background_color);
    }
    for (const prevKey of appliedRootVarsRef.current) {
      if (!(prevKey in cssVars)) {
        root.style.removeProperty(prevKey);
      }
    }
    const nextKeys: string[] = [];
    for (const [k, v] of Object.entries(cssVars)) {
      root.style.setProperty(k, v);
      nextKeys.push(k);
    }
    appliedRootVarsRef.current = nextKeys;
  }, [activeTokens.theme, activeTokens.color_scheme, activeTokens.background_color, isSystemMode, cssVars, locale]);

  useEffect(() => {
    if (typeof window === "undefined" || pageviewSentRef.current) return;
    pageviewSentRef.current = true;
    sendVisitorEvent(spec.site_id, {
      event_type: "pageview",
      path: window.location.pathname || "/",
      locale,
    });
  }, [spec.site_id, locale]);

  useEffect(() => {
    if (typeof window === "undefined") return;
    const onScroll = () => {
      setScrolledPastHero(window.scrollY > 360);
    };
    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  useEffect(() => {
    if (typeof document === "undefined") return;
    const onDelegatedClick = (event: MouseEvent) => {
      const eventEl = event.target as HTMLElement | null;
      const downloadAnchor = eventEl?.closest(
        "a[download], a[href$='.pdf'], a[href*='.pdf?'], a[href*='/media/']",
      ) as HTMLAnchorElement | null;
      if (downloadAnchor) {
        const href = downloadAnchor.getAttribute("href") ?? "";
        const assetName =
          downloadAnchor.getAttribute("download") ||
          href.split("/").pop()?.split("?")[0] ||
          "download";
        sendVisitorEvent(spec.site_id, {
          event_type: "download",
          path: typeof window !== "undefined" ? window.location.pathname : "/",
          asset_id: assetName.slice(0, 180),
          asset_kind: "link_download",
          locale,
        });
      }

      const copyWithFallback = async (text: string): Promise<boolean> => {
        if (typeof navigator !== "undefined" && navigator.clipboard?.writeText) {
          try {
            await navigator.clipboard.writeText(text);
            return true;
          } catch {
            // Fall through to execCommand fallback
          }
        }
        if (typeof document === "undefined") return false;
        const textarea = document.createElement("textarea");
        textarea.value = text;
        textarea.setAttribute("readonly", "");
        textarea.style.position = "fixed";
        textarea.style.opacity = "0";
        textarea.style.pointerEvents = "none";
        document.body.appendChild(textarea);
        textarea.select();
        let ok = false;
        try {
          ok = document.execCommand("copy");
        } catch {
          ok = false;
        } finally {
          textarea.remove();
        }
        return ok;
      };

      // Copy email on mailto: clicks and show visible toast while keeping native mailto: action
      const mailtoAnchor = eventEl?.closest(
        'a[href^="mailto:"]',
      ) as HTMLAnchorElement | null;
      if (mailtoAnchor) {
        const rawHref = mailtoAnchor.getAttribute("href") ?? "";
        const emailAddr = decodeURIComponent(
          rawHref.slice(7).split("?")[0] ?? "",
        ).trim();
        if (emailAddr) {
          void copyWithFallback(emailAddr).then((ok) => {
            if (!ok) return;
            showToast(`${t(spec, locale, "copied_email_label")}: ${emailAddr}`);
          });
        }
        return;
      }

      // If horizontal tabs are active and an anchor targets a tabbed block/slot, reveal it
      const hashAnchor = eventEl?.closest('a[href^="#"]') as HTMLAnchorElement | null;
      if (hashAnchor) {
        const rawHash = (hashAnchor.getAttribute("href") ?? "").slice(1).trim();
        if (rawHash) {
          setActiveDesktopTab((prev) => (prev === "all" ? "all" : rawHash));
        }
      }

      const target = eventEl?.closest("[data-awb-copy]") as HTMLElement | null;
      if (!target) return;
      const value = target.getAttribute("data-awb-copy") ?? "";
      if (!value) return;

      void copyWithFallback(value).then((ok) => {
        if (!ok) return;
        const copiedLabel = t(spec, locale, "copied_prompt_label");
        const labelContainer =
          target.children.length > 0
            ? (Array.from(target.querySelectorAll<HTMLElement>("span")).find(
                (el) =>
                  el.children.length === 0 &&
                  el.getAttribute("aria-hidden") !== "true" &&
                  (el.textContent ?? "").trim().length > 0,
              ) ?? null)
            : target;

        if (labelContainer) {
          if (target.dataset.awbCopyOrigLabel === undefined) {
            target.dataset.awbCopyOrigLabel = labelContainer.textContent ?? "";
          }
          labelContainer.textContent = copiedLabel;
        }

        target.setAttribute("data-awb-copied", "true");
        showToast(copiedLabel);
        window.dispatchEvent(
          new CustomEvent("awb:fill-rag-prompt", {
            detail: { text: value },
          }),
        );

        const prevTimer = copyResetTimersRef.current.get(target);
        if (prevTimer !== undefined) {
          window.clearTimeout(prevTimer);
        }
        const nextTimer = window.setTimeout(() => {
          target.removeAttribute("data-awb-copied");
          if (
            labelContainer &&
            target.dataset.awbCopyOrigLabel !== undefined
          ) {
            labelContainer.textContent = target.dataset.awbCopyOrigLabel;
          }
          copyResetTimersRef.current.delete(target);
        }, 2000);
        copyResetTimersRef.current.set(target, nextTimer);
      });
    };
    document.addEventListener("click", onDelegatedClick);
    return () => document.removeEventListener("click", onDelegatedClick);
  }, [spec.site_id, locale]);

  const activePage = spec.pages[0];
  const pageTitle = activePage
    ? pickLocalizedText(activePage.title_i18n, locale, spec.subdomain)
    : spec.subdomain;
  const pageDesc = activePage
    ? pickLocalizedText(activePage.meta_description_i18n, locale, "")
    : "";

  useEffect(() => {
    if (typeof document === "undefined") return;
    document.title = pageTitle;
    document
      .querySelector('meta[property="og:title"]')
      ?.setAttribute("content", pageTitle);
    document
      .querySelector('meta[name="twitter:title"]')
      ?.setAttribute("content", pageTitle);
    if (pageDesc) {
      document
        .querySelector('meta[name="description"]')
        ?.setAttribute("content", pageDesc);
      document
        .querySelector('meta[property="og:description"]')
        ?.setAttribute("content", pageDesc);
      document
        .querySelector('meta[name="twitter:description"]')
        ?.setAttribute("content", pageDesc);
    }
  }, [pageTitle, pageDesc]);

  useEffect(() => {
    if (!mobileNavOpen || typeof document === "undefined") return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setMobileNavOpen(false);
      }
    };
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, [mobileNavOpen]);

  const bindingById = useMemo(() => {
    return new Map(spec.inference_bindings.map((b) => [b.binding_id, b]));
  }, [spec.inference_bindings]);

  const hasEvaluatorIsland = useMemo(
    () =>
      spec.inference_bindings.some((b) => b.engine_type === "DECISION_MODEL"),
    [spec.inference_bindings],
  );
  const hasRagIsland = useMemo(
    () =>
      spec.inference_bindings.some((b) => b.engine_type === "GENERATIVE_RAG"),
    [spec.inference_bindings],
  );

  const scrollToSlotKind = (kind: "evaluator" | "rag") => {
    if (typeof document === "undefined") return;
    const selector =
      kind === "evaluator"
        ? '[data-awb-island="evaluator"]'
        : '[data-awb-island="rag"]';
    const el = document.querySelector(selector);
    if (el) {
      el.scrollIntoView({ behavior: "smooth", block: "start" });
    }
  };

  const renderComponent = (comp: ComponentSpec) => {
    const compTitle = String(
      comp.props[`title_${locale}`] ??
        comp.props.title ??
        comp.props.title_es ??
        comp.props.title_en ??
        comp.component_kind,
    );
    const binding = bindingById.get(comp.binding_id);

    const resolvedCollectionName =
      comp.collection_name ??
      (typeof comp.props.collection_name === "string"
        ? comp.props.collection_name
        : undefined);
    if (
      comp.component_kind === "CatalogIsland" ||
      ((comp.component_kind === "FilterableCardGrid" ||
        comp.engine_type === "DATABASE_ONLY") &&
        Boolean(resolvedCollectionName))
    ) {
      const colName = resolvedCollectionName || "items";
      const rawDetailMode = comp.props.detail_modal_mode;
      const detailModalMode =
        rawDetailMode === "always" || rawDetailMode === "never"
          ? rawDetailMode
          : "auto";
      return (
        <div key={comp.component_id} data-awb-island="catalog">
          <FilterableCardGrid
            siteId={spec.site_id}
            collectionName={colName}
            title={compTitle}
            locale={locale}
            spec={spec}
            initialItems={initialCollections[colName] ?? []}
            detailModalMode={detailModalMode}
            onEvaluateCard={
              hasEvaluatorIsland
                ? (summary) => {
                    setPrefillEvaluatorText(summary);
                    scrollToSlotKind("evaluator");
                  }
                : undefined
            }
            onAskRagCard={
              hasRagIsland
                ? (summary) => {
                    setPrefillRagPrompt(summary);
                    scrollToSlotKind("rag");
                  }
                : undefined
            }
          />
        </div>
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
        <div key={comp.component_id} data-awb-island="evaluator">
          <SemaphoreEvaluator
            siteId={spec.site_id}
            widgetId={comp.widget_id}
            title={compTitle}
            locale={locale}
            spec={spec}
            component={comp}
            binding={binding}
            sampleInput={sampleInput}
            prefillInput={prefillEvaluatorText}
            onOpenLegal={() => setLegalModalOpen(true)}
          />
        </div>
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
      <div key={comp.component_id} data-awb-island="rag">
        <RagSynthesisBox
          siteId={spec.site_id}
          widgetId={comp.widget_id}
          title={compTitle}
          locale={locale}
          spec={spec}
          component={comp}
          binding={binding}
          prefillPrompt={prefillRagPrompt}
          onOpenLegal={() => setLegalModalOpen(true)}
        />
      </div>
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
          id={`blk-${block.block_id}`}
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
          id={`slot-${block.slot_section_id ?? block.block_id}`}
          data-awb-slot={block.slot_section_id ?? block.block_id}
        >
          {renderComponent(block.component)}
        </div>
      );
    }

    if (block.kind === "sandbox_iframe" && block.sandbox_iframe?.enabled) {
      return (
        <div key={block.block_id} id={`blk-${block.block_id}`}>
          <SandboxIframeBlock
            title={block.block_id}
            config={block.sandbox_iframe}
            tokens={activeTokens}
            spec={spec}
            locale={locale}
          />
        </div>
      );
    }

    return null;
  };

  const blocks = useMemo(
    () => [...(activePage?.blocks ?? [])].sort((a, b) => a.order - b.order),
    [activePage],
  );
  const legacySections = useMemo(
    () => [...(activePage?.sections ?? [])].sort((a, b) => a.order - b.order),
    [activePage],
  );

  const fxSpeed = spec.visual_effects_speed ?? "normal";
  const fxDurationScale = fxSpeed === "slow" ? 1.65 : fxSpeed === "fast" ? 0.65 : 1;
  const disabledFx = spec.disabled_visual_effects ?? [];

  useReactBitsEnhancer(
    mainRef,
    [blocks, locale, activeStyleId, fxSpeed, disabledFx.join(",")],
    { speed: fxSpeed, disabledEffects: disabledFx },
  );

  const hasEmbeddedFooter = useMemo(
    () =>
      blocks.some(
        (blk) =>
          blk.kind === "free_html" &&
          /<footer\b/i.test(
            pickLocalizedText(
              blk.html_i18n,
              locale,
              blk.html_i18n[spec.default_locale] ?? "",
            ),
          ),
      ),
    [blocks, locale, spec.default_locale],
  );

  const showThemes =
    spec.show_theme_selector === true && selectableStyles.length > 0;
  const effectiveLocales =
    spec.supported_locales.length > 0
      ? spec.supported_locales
      : (["es", "en"] as LocaleCode[]);
  const showLocales = effectiveLocales.length > 1;

  const navLinks = useMemo(() => {
    if (blocks.length > 0) {
      const links: Array<{ href: string; label: string }> = [];
      for (const blk of blocks) {
        if (blk.kind === "special_slot" && blk.component) {
          const rawLabel = String(
            blk.component.props[`title_${locale}`] ??
              blk.component.props.title ??
              blk.slot_section_id ??
              blk.block_id,
          ).trim();
          if (rawLabel) {
            links.push({
              href: `#slot-${blk.slot_section_id ?? blk.block_id}`,
              label: rawLabel,
            });
          }
        }
        if (links.length >= 4) break;
      }
      return links;
    }
    return legacySections
      .slice(0, 4)
      .map((s) => ({
        href: `#${s.section_id}`,
        label: pickLocalizedText(s.title_i18n, locale, s.section_id).trim(),
      }))
      .filter((lnk) => lnk.label.length > 0);
  }, [blocks, legacySections, locale]);

  const layoutWidthMode = activeTokens.layout_width ?? "wide";
  const layoutDensityMode = activeTokens.layout_density ?? "balanced";
  const desktopLayoutMode = activeTokens.desktop_layout ?? "vertical_grids";

  const containerWidthClass =
    layoutWidthMode === "ultrawide"
      ? "max-w-[1536px]"
      : layoutWidthMode === "standard"
        ? "max-w-6xl"
        : "max-w-[1360px]";

  const sectionGapCss =
    layoutDensityMode === "compact"
      ? "clamp(1.15rem, 2.2vw, 1.65rem)"
      : layoutDensityMode === "editorial"
        ? "clamp(2.75rem, 4.8vw, 3.75rem)"
        : "clamp(1.85rem, 3.4vw, 2.55rem)";

  const mainPaddingClass =
    layoutDensityMode === "compact"
      ? "px-4 py-5 sm:px-6 sm:py-7 lg:px-8"
      : layoutDensityMode === "editorial"
        ? "px-4 py-10 sm:px-6 sm:py-16 lg:px-8"
        : "px-4 py-8 sm:px-6 sm:py-11 lg:px-8";

  const getBlockDomId = (blk: PageBlockSpec): string =>
    blk.kind === "special_slot"
      ? `slot-${blk.slot_section_id ?? blk.block_id}`
      : `blk-${blk.block_id}`;

  const getBlockTabLabel = (blk: PageBlockSpec, idx: number): string => {
    if (blk.kind === "special_slot" && blk.component) {
      const raw = String(
        blk.component.props[`title_${locale}`] ??
          blk.component.props.title ??
          blk.slot_section_id ??
          blk.block_id,
      ).trim();
      if (raw) return raw;
    }
    if (blk.kind === "free_html") {
      const html = pickLocalizedText(
        blk.html_i18n,
        locale,
        blk.html_i18n[spec.default_locale] ?? "",
      );
      const headingMatch = html.match(/<h[1-3][^>]*>([\s\S]*?)<\/h[1-3]>/i);
      if (headingMatch?.[1]) {
        const plain = headingMatch[1].replace(/<[^>]+>/g, "").trim();
        if (plain) return plain.slice(0, 42);
      }
    }
    return blk.block_id.replace(/[-_]+/g, " ").trim() || `#${idx + 1}`;
  };

  const isBlockFullSpanInSplit = (blk: PageBlockSpec, idx: number): boolean => {
    if (idx === 0) return true;
    if (blk.kind === "free_html") {
      const html = pickLocalizedText(
        blk.html_i18n,
        locale,
        blk.html_i18n[spec.default_locale] ?? "",
      );
      if (/<footer\b|awb-hero|awb-cta-band|awb-showcase-stage/i.test(html)) {
        return true;
      }
    }
    return false;
  };

  const navBrandTitle =
    pageTitle.split(/\s+[—–|]\s+/)[0]?.trim() || pageTitle;
  const initials = (pageTitle || spec.subdomain || "A")
    .trim()
    .charAt(0)
    .toUpperCase();

  const footerCfg = spec.footer_config ?? null;
  const footerBrand =
    pickLocalizedText(footerCfg?.brand_i18n, locale, "").trim() || pageTitle;
  const footerTagline =
    pickLocalizedText(footerCfg?.tagline_i18n, locale, "").trim() || pageDesc;
  const footerCopyright =
    pickLocalizedText(footerCfg?.copyright_i18n, locale, "").trim() ||
    `© ${new Date().getFullYear()} ${footerBrand}`;
  const showFooterSections = footerCfg?.show_sections !== false;
  const showFooterPoweredBy = footerCfg?.show_powered_by !== false;
  const footerCustomLinks = (footerCfg?.custom_links ?? [])
    .map((lnk) => ({
      url: (lnk.url ?? "").trim(),
      label: (
        locale === "en"
          ? lnk.label_en || lnk.label_es
          : lnk.label_es || lnk.label_en
      ).trim(),
    }))
    .filter((lnk) => lnk.url.length > 0 && lnk.label.length > 0);

  const tabbableBlocks = useMemo(() => {
    if (desktopLayoutMode !== "horizontal_tabs" || blocks.length <= 2) {
      return [];
    }
    return blocks.slice(1).map((blk, i) => ({
      id: getBlockDomId(blk),
      label: getBlockTabLabel(blk, i + 1),
      block: blk,
    }));
  }, [desktopLayoutMode, blocks, locale]);

  return (
    <div
      data-awb-theme={activeTokens.theme}
      data-style-id={activeTokens.style_id ?? activeTokens.theme}
      data-awb-density={layoutDensityMode}
      data-awb-desktop-layout={desktopLayoutMode}
      style={
        {
          ...cssVars,
          "--awb-fx-duration-scale": String(fxDurationScale),
        } as CSSProperties
      }
      className="min-h-screen overflow-x-clip bg-awb-bg text-awb-text transition-colors duration-200"
    >
      <span role="status" aria-live="polite" className="sr-only">
        {copyAnnouncement}
      </span>
      <div
        role="region"
        aria-label={t(spec, locale, "notifications_region_label")}
        className="awb-toast-region"
      >
        {toastMessage && (
          <div
            ref={toastRef}
            {...({ popover: "manual" } as Record<string, string>)}
            role="status"
            onMouseEnter={() => setToastPaused(true)}
            onMouseLeave={() => setToastPaused(false)}
            onFocus={() => setToastPaused(true)}
            onBlur={() => setToastPaused(false)}
            className="awb-toast-card"
          >
            <span aria-hidden="true">✓</span>
            <span className="truncate">{toastMessage}</span>
            <button
              type="button"
              onClick={dismissToast}
              aria-label={t(spec, locale, "close_label")}
              className="awb-toast-close"
            >
              ✕
            </button>
          </div>
        )}
      </div>
      {/* Sticky Minimalist Editorial Navbar */}
      <nav
        aria-label="Site navigation"
        className="awb-sticky-nav sticky top-0 z-30"
      >
        <div className={`mx-auto flex ${containerWidthClass} items-center justify-between gap-2 px-3 py-3 sm:gap-3 sm:px-6 lg:px-8`}>
          <a
            href="#"
            title={pageTitle}
            aria-label={pageTitle}
            className="flex min-w-0 flex-1 items-center gap-2 text-sm font-bold tracking-tight text-awb-text lg:flex-initial lg:max-w-[18rem]"
          >
            <span
              aria-hidden="true"
              className="flex h-7 w-7 shrink-0 items-center justify-center rounded-lg text-xs font-extrabold"
              style={{
                backgroundColor: "var(--awb-active-bg)",
                color: "var(--awb-active-text)",
              }}
            >
              {initials}
            </span>
            <span className="truncate font-heading">{navBrandTitle}</span>
          </a>

          {navLinks.length > 0 && (
            <div className="hidden min-w-0 flex-1 items-center justify-center gap-5 overflow-hidden lg:flex">
              {navLinks.map((lnk) => (
                <a
                  key={lnk.href}
                  href={lnk.href}
                  title={lnk.label}
                  className="min-w-0 max-w-[15rem] truncate text-xs font-medium text-awb-muted transition hover:text-awb-text xl:max-w-[22rem]"
                >
                  {lnk.label}
                </a>
              ))}
            </div>
          )}

          <div className="flex shrink-0 items-center gap-2">
            {(showThemes || showLocales) && (
              <ThemeLocaleToolbar
                spec={spec}
                styles={selectableStyles}
                activeStyleId={activeStyleId}
                isSystemMode={isSystemMode}
                autoSystemAvailable={autoSystemEnabled}
                systemPrefersDark={systemPrefersDark}
                locale={locale}
                onStyleChange={handleManualStyleChange}
                onSelectSystemMode={handleSelectSystemMode}
                onLocaleChange={setLocale}
                compact
              />
            )}
            {navLinks[0] && (
              <a
                href={navLinks[0].href}
                aria-hidden={!scrolledPastHero}
                tabIndex={scrolledPastHero ? undefined : -1}
                className={`hidden whitespace-nowrap rounded-full px-3.5 py-1.5 text-xs font-semibold transition-all duration-200 xl:inline-flex ${
                  scrolledPastHero
                    ? "opacity-100 translate-y-0"
                    : "pointer-events-none opacity-0 -translate-y-1"
                }`}
                style={{
                  backgroundColor: "var(--awb-active-bg)",
                  color: "var(--awb-active-text)",
                }}
              >
                {t(spec, locale, "explore_cta")}
              </a>
            )}
            {navLinks.length > 0 && (
              <button
                type="button"
                aria-expanded={mobileNavOpen}
                aria-controls="awb-mobile-nav"
                aria-label={t(spec, locale, "menu_toggle_label")}
                onClick={() => setMobileNavOpen((prev) => !prev)}
                className="inline-flex h-8 w-8 items-center justify-center rounded-lg border border-awb-border bg-awb-surface text-awb-text transition hover:opacity-85 lg:hidden"
              >
                <span aria-hidden="true" className="text-sm leading-none">
                  {mobileNavOpen ? "✕" : "☰"}
                </span>
              </button>
            )}
          </div>
        </div>

        {mobileNavOpen && navLinks.length > 0 && (
          <div
            id="awb-mobile-nav"
            className="border-t border-awb-border bg-awb-bg/95 px-4 py-3 backdrop-blur-md lg:hidden"
          >
            <div className="mx-auto flex max-w-6xl flex-col gap-1">
              {navLinks.map((lnk) => (
                <a
                  key={lnk.href}
                  href={lnk.href}
                  onClick={() => setMobileNavOpen(false)}
                  className="rounded-lg px-3 py-2 text-sm font-medium text-awb-text transition hover:bg-awb-surface"
                >
                  {lnk.label}
                </a>
              ))}
            </div>
          </div>
        )}
      </nav>

      <div className={`mx-auto ${containerWidthClass} ${mainPaddingClass}`}>
        {blocks.length === 0 && (
          <header className="mb-10 space-y-4">
            <div className="min-w-0 flex-1 space-y-2">
              <h1 className="font-heading text-3xl font-extrabold tracking-tight sm:text-5xl">
                {pageTitle}
              </h1>
              {pageDesc && (
                <p className="max-w-3xl text-sm text-awb-muted sm:text-base">
                  {pageDesc}
                </p>
              )}
            </div>
          </header>
        )}

        <main
          ref={mainRef}
          className={
            blocks.length > 0 && desktopLayoutMode === "horizontal_split"
              ? "awb-desktop-split-grid min-w-0"
              : "flex min-w-0 flex-col"
          }
          style={{ gap: sectionGapCss }}
        >
          {blocks.length > 0 ? (
            desktopLayoutMode === "horizontal_tabs" && tabbableBlocks.length > 0 ? (
              <>
                {renderBlock(blocks[0])}
                <div
                  role="tablist"
                  aria-label={t(spec, locale, "footer_sections_label")}
                  className="flex flex-wrap items-center gap-2 border-b border-awb-border pb-3"
                >
                  <button
                    type="button"
                    role="tab"
                    aria-selected={activeDesktopTab === "all"}
                    onClick={() => setActiveDesktopTab("all")}
                    className={`rounded-full border px-3.5 py-1.5 text-xs font-semibold transition ${
                      activeDesktopTab === "all"
                        ? "shadow-sm"
                        : "border-awb-border bg-awb-surface text-awb-text hover:opacity-85"
                    }`}
                    style={
                      activeDesktopTab === "all"
                        ? {
                            backgroundColor: "var(--awb-active-bg)",
                            color: "var(--awb-active-text)",
                            borderColor: "var(--awb-active-bg)",
                          }
                        : undefined
                    }
                  >
                    {t(spec, locale, "tabs_all_sections")}
                  </button>
                  {tabbableBlocks.map((tab) => {
                    const isSelected = activeDesktopTab === tab.id;
                    return (
                      <button
                        key={tab.id}
                        type="button"
                        role="tab"
                        aria-selected={isSelected}
                        onClick={() => setActiveDesktopTab(tab.id)}
                        className={`max-w-[16rem] truncate rounded-full border px-3.5 py-1.5 text-xs font-semibold transition ${
                          isSelected
                            ? "shadow-sm"
                            : "border-awb-border bg-awb-surface text-awb-text hover:opacity-85"
                        }`}
                        style={
                          isSelected
                            ? {
                                backgroundColor: "var(--awb-active-bg)",
                                color: "var(--awb-active-text)",
                                borderColor: "var(--awb-active-bg)",
                              }
                            : undefined
                        }
                      >
                        {tab.label}
                      </button>
                    );
                  })}
                </div>
                {tabbableBlocks
                  .filter(
                    (tab) =>
                      activeDesktopTab === "all" || activeDesktopTab === tab.id,
                  )
                  .map((tab) => (
                    <div key={tab.id} role="tabpanel">
                      {renderBlock(tab.block)}
                    </div>
                  ))}
              </>
            ) : desktopLayoutMode === "horizontal_split" ? (
              blocks.map((blk, idx) => {
                const fullSpan = isBlockFullSpanInSplit(blk, idx);
                return (
                  <div
                    key={blk.block_id}
                    className={fullSpan ? "awb-split-full min-w-0" : "min-w-0"}
                  >
                    {renderBlock(blk)}
                  </div>
                );
              })
            ) : (
              blocks.map((blk) => renderBlock(blk))
            )
          ) : (
            legacySections.map((section) => {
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
            })
          )}
        </main>
      </div>

      {/* Editorial Dark Footer (or slim bar if free_html already embeds a <footer>) */}
      {hasEmbeddedFooter ? (
        <div
          role="region"
          aria-label={t(spec, locale, "footer_powered")}
          className="mt-8 border-t border-awb-border/70 bg-awb-surface/50 text-awb-muted"
        >
          <div className={`mx-auto flex ${containerWidthClass} flex-col gap-3 px-4 py-6 text-xs sm:px-6 lg:px-8`}>
            {showFooterSections && navLinks.length > 0 && (
              <div className="flex flex-wrap items-center gap-x-4 gap-y-1.5">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-awb-muted/80">
                  {t(spec, locale, "footer_sections_label")}:
                </span>
                {navLinks.map((lnk) => (
                  <a
                    key={lnk.href}
                    href={lnk.href}
                    className="font-medium text-awb-text/80 transition hover:text-awb-text"
                  >
                    {lnk.label}
                  </a>
                ))}
              </div>
            )}

            {footerCustomLinks.length > 0 && (
              <div className="flex flex-wrap items-center gap-x-4 gap-y-1.5">
                {footerCustomLinks.map((lnk, idx) => {
                  const isExternal = /^https?:\/\//i.test(lnk.url);
                  return (
                    <a
                      key={`${lnk.url}-${idx}`}
                      href={lnk.url}
                      target={isExternal ? "_blank" : undefined}
                      rel={isExternal ? "noopener noreferrer" : undefined}
                      className="font-medium text-awb-text/80 underline-offset-2 transition hover:text-awb-text hover:underline"
                    >
                      {lnk.label}
                    </a>
                  );
                })}
              </div>
            )}

            <div className="flex flex-wrap items-center justify-between gap-3 text-[11px]">
              <span>{footerCopyright}</span>
              <div className="flex flex-wrap items-center gap-4">
                <button
                  type="button"
                  onClick={() => setLegalModalOpen(true)}
                  className="underline underline-offset-2 transition hover:text-awb-text"
                >
                  {t(spec, locale, "footer_legal_link")}
                </button>
                <a
                  href="#"
                  className="transition hover:text-awb-text"
                >
                  {t(spec, locale, "footer_back_to_top")} ↑
                </a>
                {showFooterPoweredBy && (
                  <span>
                    {t(spec, locale, "footer_powered")}{" "}
                    <a
                      href="https://github.com/flm33p/gcp-agentic-web-builder"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="underline underline-offset-2 transition hover:text-awb-text"
                    >
                      gcp-agentic-web-builder
                    </a>
                  </span>
                )}
              </div>
            </div>
          </div>
        </div>
      ) : (
        <footer className="mt-16 border-t border-zinc-800 bg-zinc-950 text-zinc-300">
          <div className={`mx-auto ${containerWidthClass} space-y-8 px-4 py-12 sm:px-6 lg:px-8`}>
            <div className="flex flex-wrap items-start justify-between gap-6">
              <div className="max-w-md space-y-2">
                <p className="font-heading text-base font-bold text-white">
                  {footerBrand}
                </p>
                {footerTagline && (
                  <p className="text-xs leading-relaxed text-zinc-400">
                    {footerTagline}
                  </p>
                )}
              </div>

              <div className="flex flex-col items-start gap-2.5 sm:items-end">
                {showFooterSections && navLinks.length > 0 && (
                  <div className="flex flex-wrap items-center gap-x-4 gap-y-2 text-xs">
                    <span className="text-[11px] font-semibold uppercase tracking-wider text-zinc-500">
                      {t(spec, locale, "footer_sections_label")}:
                    </span>
                    {navLinks.map((lnk) => (
                      <a
                        key={lnk.href}
                        href={lnk.href}
                        className="text-zinc-400 transition hover:text-white"
                      >
                        {lnk.label}
                      </a>
                    ))}
                  </div>
                )}

                {footerCustomLinks.length > 0 && (
                  <div className="flex flex-wrap items-center gap-x-4 gap-y-2 text-xs">
                    {footerCustomLinks.map((lnk, idx) => {
                      const isExternal = /^https?:\/\//i.test(lnk.url);
                      return (
                        <a
                          key={`${lnk.url}-${idx}`}
                          href={lnk.url}
                          target={isExternal ? "_blank" : undefined}
                          rel={isExternal ? "noopener noreferrer" : undefined}
                          className="text-zinc-300 underline-offset-2 transition hover:text-white hover:underline"
                        >
                          {lnk.label}
                        </a>
                      );
                    })}
                  </div>
                )}
              </div>
            </div>

            <div className="flex flex-wrap items-center justify-between gap-3 border-t border-zinc-800/80 pt-6 text-[11px] text-zinc-400">
              <span>{footerCopyright}</span>
              <div className="flex flex-wrap items-center gap-4">
                <button
                  type="button"
                  onClick={() => setLegalModalOpen(true)}
                  className="underline underline-offset-2 transition hover:text-white"
                >
                  {t(spec, locale, "footer_legal_link")}
                </button>
                <a
                  href="#"
                  className="transition hover:text-white"
                >
                  {t(spec, locale, "footer_back_to_top")} ↑
                </a>
                {showFooterPoweredBy && (
                  <span>
                    {t(spec, locale, "footer_powered")}{" "}
                    <a
                      href="https://github.com/flm33p/gcp-agentic-web-builder"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="underline underline-offset-2 transition hover:text-white"
                    >
                      gcp-agentic-web-builder
                    </a>
                  </span>
                )}
              </div>
            </div>
          </div>
        </footer>
      )}

      <LegalPrivacyModal
        open={legalModalOpen}
        onClose={() => setLegalModalOpen(false)}
        spec={spec}
        locale={locale}
        legal={legal}
      />
    </div>
  );
}
