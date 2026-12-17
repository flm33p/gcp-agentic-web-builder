import { useEffect, useMemo, useState } from "react";
import type { LocaleCode, SiteSpec } from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import {
  type CatalogDetailModalMode,
  type NormalizedCatalogCard,
  collectAvailableCategories,
  collectAvailableTags,
  filterCatalogItems,
  formatCatalogLinkLabel,
  normalizeCatalogCard,
  shouldShowCatalogDetailButton,
} from "../../lib/catalog-helpers.ts";
import { t } from "../../lib/i18n.ts";
import { MarkdownBlocksView } from "./MarkdownBlocksView.tsx";

export interface FilterableCardGridProps {
  siteId: string;
  collectionName: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  initialItems: Record<string, unknown>[];
  detailModalMode?: CatalogDetailModalMode;
  onEvaluateCard?: (cardSummary: string) => void;
  onAskRagCard?: (cardSummary: string) => void;
}

export function FilterableCardGrid({
  siteId,
  collectionName,
  title,
  locale,
  spec,
  initialItems,
  detailModalMode = "auto",
  onEvaluateCard,
  onAskRagCard,
}: FilterableCardGridProps) {
  const [cachedAllItems, setCachedAllItems] =
    useState<Record<string, unknown>[]>(initialItems);
  const [items, setItems] = useState<Record<string, unknown>[]>(initialItems);
  const [selectedCategory, setSelectedCategory] = useState<string>("");
  const [selectedTag, setSelectedTag] = useState<string>("");
  const [searchTerm, setSearchTerm] = useState<string>("");
  const [viewMode, setViewMode] = useState<"grid" | "list">("grid");
  const [quickViewCard, setQuickViewCard] =
    useState<NormalizedCatalogCard | null>(null);
  const [activeMediaByCard, setActiveMediaByCard] = useState<
    Record<string, number>
  >({});

  useEffect(() => {
    setCachedAllItems(initialItems);
    setItems(initialItems);
  }, [initialItems]);

  const availableCategories = useMemo(
    () => collectAvailableCategories(cachedAllItems, locale),
    [cachedAllItems, locale],
  );
  const availableTags = useMemo(
    () => collectAvailableTags(cachedAllItems, locale),
    [cachedAllItems, locale],
  );

  useEffect(() => {
    let resetNeeded = false;
    if (selectedCategory && !availableCategories.includes(selectedCategory)) {
      setSelectedCategory("");
      resetNeeded = true;
    }
    if (selectedTag && !availableTags.includes(selectedTag)) {
      setSelectedTag("");
      resetNeeded = true;
    }
    if (resetNeeded) {
      setItems(cachedAllItems);
    }
  }, [locale, availableCategories, availableTags, selectedCategory, selectedTag, cachedAllItems]);

  useEffect(() => {
    if (!quickViewCard || typeof document === "undefined") return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setQuickViewCard(null);
      }
    };
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, [quickViewCard]);

  const applyCombinedFilter = async (nextCategory: string, nextTag: string) => {
    setSelectedCategory(nextCategory);
    setSelectedTag(nextTag);
    const localFiltered = filterCatalogItems(cachedAllItems, {
      category: nextCategory,
      tag: nextTag,
    });
    setItems(localFiltered);

    try {
      const client = new DataPlaneClient({ baseUrl: "", allowFallback: false });
      const res = await client.fetchSiteCollection(siteId, collectionName, {
        category: nextCategory || undefined,
        tag: nextTag || undefined,
        limit: 50,
        throwOnError: true,
      });
      if (Array.isArray(res.items)) {
        if (!nextCategory && !nextTag) {
          setCachedAllItems(res.items);
          setItems(res.items);
        } else if (res.items.length > 0 || localFiltered.length === 0) {
          setItems(res.items);
        }
      }
    } catch {
      // Keep local filtered items if offline/transiently throttled
    }
  };

  const visibleItems = useMemo(
    () =>
      filterCatalogItems(items, {
        category: selectedCategory,
        tag: selectedTag,
        searchTerm,
        locale,
      }),
    [items, selectedCategory, selectedTag, searchTerm, locale],
  );

  const cards = useMemo(
    () =>
      visibleItems.map((item, idx) =>
        normalizeCatalogCard(item, spec, siteId, locale, idx),
      ),
    [visibleItems, spec, siteId, locale],
  );

  const formatCardSummary = (card: NormalizedCatalogCard): string => {
    const attrStr = card.attributes
      .map((a) => `${a.label}: ${a.value}`)
      .join(", ");
    return [card.title, card.summary, card.description, attrStr, card.url]
      .filter(Boolean)
      .join(" · ");
  };

  return (
    <div className="min-w-0 max-w-full space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap items-baseline gap-3">
          {title ? (
            <h3 className="font-heading text-xl font-bold">{title}</h3>
          ) : (
            <div />
          )}
          <span className="text-xs font-medium text-awb-muted">
            {t(spec, locale, "showing_items")} {cards.length}{" "}
            {t(spec, locale, "of_items")} {cachedAllItems.length}
          </span>
        </div>

        <div className="flex w-full flex-wrap items-center gap-2 sm:w-auto">
          <div className="relative min-w-[14rem] flex-1 sm:w-80 sm:flex-initial md:w-96">
            <span
              aria-hidden="true"
              className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-xs text-awb-muted"
            >
              🔍
            </span>
            <input
              type="search"
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
              placeholder={t(spec, locale, "search_placeholder")}
              aria-label={t(spec, locale, "search_placeholder")}
              className="w-full border border-awb-border bg-awb-bg py-2 pl-8 pr-3 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
              style={{ borderRadius: "var(--awb-radius)" }}
            />
          </div>

          <div
            role="group"
            aria-label="Layout"
            className="inline-flex border border-awb-border bg-awb-surface p-0.5"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            <button
              type="button"
              aria-pressed={viewMode === "grid"}
              onClick={() => setViewMode("grid")}
              className={`px-2.5 py-1 text-xs font-semibold ${
                viewMode === "grid"
                  ? "awb-pill-active"
                  : "text-awb-muted hover:text-awb-text"
              }`}
              style={
                viewMode === "grid"
                  ? {
                      backgroundColor: "var(--awb-active-bg)",
                      color: "var(--awb-active-text)",
                      borderRadius: "calc(var(--awb-radius) - 2px)",
                    }
                  : undefined
              }
            >
              {t(spec, locale, "view_grid")}
            </button>
            <button
              type="button"
              aria-pressed={viewMode === "list"}
              onClick={() => setViewMode("list")}
              className={`px-2.5 py-1 text-xs font-semibold ${
                viewMode === "list"
                  ? "awb-pill-active"
                  : "text-awb-muted hover:text-awb-text"
              }`}
              style={
                viewMode === "list"
                  ? {
                      backgroundColor: "var(--awb-active-bg)",
                      color: "var(--awb-active-text)",
                      borderRadius: "calc(var(--awb-radius) - 2px)",
                    }
                  : undefined
              }
            >
              {t(spec, locale, "view_list")}
            </button>
          </div>
        </div>
      </div>

      {availableCategories.length > 0 && (
        <div
          className="flex flex-wrap items-center gap-1.5 border border-awb-border bg-awb-surface p-1.5"
          style={{ borderRadius: "var(--awb-radius)" }}
        >
          <span className="px-2 text-[11px] font-bold uppercase tracking-wider text-awb-muted">
            {t(spec, locale, "category_label")}:
          </span>
          <button
            type="button"
            aria-pressed={selectedCategory === ""}
            onClick={() => void applyCombinedFilter("", selectedTag)}
            className={`px-3 py-1 text-xs font-semibold transition ${
              selectedCategory === ""
                ? "awb-pill-active shadow-sm"
                : "text-awb-muted hover:text-awb-text"
            }`}
            style={
              selectedCategory === ""
                ? {
                    backgroundColor: "var(--awb-active-bg)",
                    color: "var(--awb-active-text)",
                    borderRadius: "calc(var(--awb-radius) - 4px)",
                  }
                : { borderRadius: "calc(var(--awb-radius) - 4px)" }
            }
          >
            {t(spec, locale, "all_categories")}
          </button>
          {availableCategories.map((cat) => {
            const active = selectedCategory === cat;
            return (
              <button
                key={cat}
                type="button"
                aria-pressed={active}
                onClick={() => void applyCombinedFilter(cat, selectedTag)}
                className={`px-3 py-1 text-xs font-semibold transition ${
                  active
                    ? "awb-pill-active shadow-sm"
                    : "text-awb-muted hover:text-awb-text"
                }`}
                style={
                  active
                    ? {
                        backgroundColor: "var(--awb-active-bg)",
                        color: "var(--awb-active-text)",
                        borderRadius: "calc(var(--awb-radius) - 4px)",
                      }
                    : { borderRadius: "calc(var(--awb-radius) - 4px)" }
                }
              >
                {cat}
              </button>
            );
          })}
        </div>
      )}

      {availableTags.length > 0 && (
        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            aria-pressed={selectedTag === ""}
            onClick={() => void applyCombinedFilter(selectedCategory, "")}
            className={`border px-2.5 py-0.5 text-[11px] font-medium transition ${
              selectedTag === ""
                ? "awb-pill-active font-semibold"
                : "border-awb-border text-awb-muted hover:text-awb-text"
            }`}
            style={
              selectedTag === ""
                ? {
                    backgroundColor: "var(--awb-active-bg)",
                    color: "var(--awb-active-text)",
                    borderColor: "var(--awb-active-bg)",
                    borderRadius: "999px",
                  }
                : { borderRadius: "999px" }
            }
          >
            {t(spec, locale, "all_tags")}
          </button>
          {availableTags.map((tag) => {
            const active = selectedTag === tag;
            return (
              <button
                key={tag}
                type="button"
                aria-pressed={active}
                onClick={() => void applyCombinedFilter(selectedCategory, tag)}
                className={`border px-2.5 py-0.5 text-[11px] font-medium transition ${
                  active
                    ? "awb-pill-active font-semibold"
                    : "border-awb-border text-awb-muted hover:text-awb-text"
                }`}
                style={
                  active
                    ? {
                        backgroundColor: "var(--awb-active-bg)",
                        color: "var(--awb-active-text)",
                        borderColor: "var(--awb-active-bg)",
                        borderRadius: "999px",
                      }
                    : { borderRadius: "999px" }
                }
              >
                #{tag}
              </button>
            );
          })}
        </div>
      )}

      {cards.length === 0 ? (
        <p className="awb-surface-card p-6 text-sm text-awb-muted">
          {t(spec, locale, "no_items")}
        </p>
      ) : (
        <div
          className={
            viewMode === "list"
              ? "min-w-0 max-w-full space-y-3"
              : "grid min-w-0 max-w-full grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-3"
          }
        >
          {cards.map((card) => {
            const mediaIndex = activeMediaByCard[card.id] ?? 0;
            const currentMedia = card.media[mediaIndex] ?? card.media[0];
            return (
              <article
                key={card.id}
                className={`awb-surface-card flex min-w-0 max-w-full justify-between gap-4 overflow-hidden p-5 transition hover:-translate-y-0.5 ${
                  viewMode === "list"
                    ? "flex-col sm:flex-row sm:items-stretch"
                    : "flex-col"
                }`}
              >
                <div
                  className={
                    viewMode === "list"
                      ? "flex min-w-0 flex-1 flex-col gap-4 sm:flex-row sm:flex-nowrap sm:items-start"
                      : "min-w-0 space-y-3"
                  }
                >
                  {currentMedia && (
                    <div
                      className={
                        viewMode === "list"
                          ? "w-full shrink-0 sm:w-40 md:w-44"
                          : "space-y-1.5"
                      }
                    >
                      <div
                        className="overflow-hidden border border-awb-border bg-black/15"
                        style={{ borderRadius: "var(--awb-radius)" }}
                      >
                        {currentMedia.isVideo ? (
                          <video
                            controls
                            preload="metadata"
                            className="aspect-[16/10] w-full object-cover"
                          >
                            <source
                              src={currentMedia.src}
                              type={currentMedia.mimeType}
                            />
                          </video>
                        ) : (
                          <img
                            src={currentMedia.src}
                            alt={currentMedia.alt}
                            loading="lazy"
                            className="aspect-[16/10] w-full object-cover"
                          />
                        )}
                      </div>
                      {card.media.length > 1 && (
                        <div className="mt-1.5 flex items-center justify-center gap-1.5">
                          {card.media.map((m, mIdx) => (
                            <button
                              key={m.assetId}
                              type="button"
                              aria-label={`${card.title ?? card.id} media ${mIdx + 1}`}
                              onClick={() =>
                                setActiveMediaByCard((prev) => ({
                                  ...prev,
                                  [card.id]: mIdx,
                                }))
                              }
                              className={`h-5 px-2 text-[10px] font-semibold border ${
                                mIdx === mediaIndex
                                  ? "awb-pill-active"
                                  : "border-awb-border text-awb-muted"
                              }`}
                              style={{ borderRadius: "var(--awb-radius)" }}
                            >
                              {mIdx + 1}
                            </button>
                          ))}
                        </div>
                      )}
                    </div>
                  )}

                  <div className="min-w-0 flex-1 space-y-2">
                    {card.category && (
                      <div>
                        <span className="inline-block border border-awb-border bg-awb-bg px-2.5 py-0.5 text-[11px] font-semibold text-awb-primary" style={{ borderRadius: "var(--awb-radius)" }}>
                          {card.category}
                        </span>
                      </div>
                    )}

                    {card.title && (
                      <h4 className="break-words font-heading text-base font-bold leading-snug">
                        {card.title}
                      </h4>
                    )}

                    {card.summary && (
                      <p className="break-words text-sm text-awb-muted">{card.summary}</p>
                    )}

                    {card.description && card.description !== card.summary && (
                      <p className="line-clamp-3 break-words text-xs leading-relaxed text-awb-text">
                        {card.description}
                      </p>
                    )}

                    {card.attributes.length > 0 && (
                      <dl className="flex flex-wrap gap-1.5 pt-1">
                        {card.attributes.slice(0, 4).map((attr) => (
                          <div
                            key={attr.key}
                            className="border border-awb-border bg-awb-bg px-2 py-0.5 text-[11px]"
                            style={{ borderRadius: "var(--awb-radius)" }}
                          >
                            <dt className="inline font-semibold text-awb-muted">
                              {attr.label}:{" "}
                            </dt>
                            <dd className="inline font-medium text-awb-text">
                              {attr.value}
                            </dd>
                          </div>
                        ))}
                      </dl>
                    )}
                  </div>
                </div>

                <div
                  className={`flex flex-wrap items-center justify-between gap-2 border-awb-border ${
                    viewMode === "list"
                      ? "mt-2 border-t pt-3 sm:mt-0 sm:w-52 md:w-60 sm:shrink-0 sm:flex-col sm:items-end sm:justify-between sm:self-stretch sm:border-l sm:border-t-0 sm:pl-4 sm:pt-0"
                      : "mt-2 border-t pt-3"
                  }`}
                >
                  <div
                    className={
                      viewMode === "list"
                        ? "flex flex-wrap gap-1.5 sm:justify-end"
                        : "flex flex-wrap gap-1.5"
                    }
                  >
                    {card.tags.map((tag) => (
                      <span
                        key={tag}
                        className="awb-badge-accent px-2 py-0.5 text-[11px] font-medium"
                      >
                        {tag}
                      </span>
                    ))}
                  </div>
                  {(() => {
                    const showDetailBtn = shouldShowCatalogDetailButton(
                      card,
                      detailModalMode,
                    );
                    if (!showDetailBtn && !card.url) {
                      return null;
                    }
                    return (
                      <div className="flex flex-wrap items-center gap-2">
                        {showDetailBtn && (
                          <button
                            type="button"
                            onClick={() => setQuickViewCard(card)}
                            className="border border-awb-border bg-awb-bg px-3 py-1 text-xs font-semibold text-awb-text transition hover:border-awb-primary hover:text-awb-primary"
                            style={{ borderRadius: "999px" }}
                          >
                            {t(spec, locale, "quick_view")}
                          </button>
                        )}
                        {card.url && (
                          <a
                            href={card.url}
                            target="_blank"
                            rel="noopener noreferrer"
                            className="inline-flex items-center gap-1.5 border border-awb-border bg-awb-surface px-3 py-1 text-xs font-semibold text-awb-text transition hover:border-awb-primary hover:text-awb-primary"
                            style={{ borderRadius: "999px" }}
                          >
                            <span>{formatCatalogLinkLabel(card.url, locale)}</span>
                            <svg
                              aria-hidden="true"
                              viewBox="0 0 16 16"
                              fill="none"
                              stroke="currentColor"
                              strokeWidth="1.75"
                              strokeLinecap="round"
                              strokeLinejoin="round"
                              className="h-3 w-3 shrink-0 opacity-80"
                            >
                              <path d="M5 11L11 5" />
                              <path d="M6 5h5v5" />
                            </svg>
                          </a>
                        )}
                      </div>
                    );
                  })()}
                </div>
              </article>
            );
          })}
        </div>
      )}

      {quickViewCard && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label={quickViewCard.title ?? quickViewCard.id}
          onClick={() => setQuickViewCard(null)}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4 backdrop-blur-sm"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="awb-surface-card max-h-[88vh] w-full max-w-2xl space-y-4 overflow-y-auto p-6 shadow-2xl"
          >
            <div className="flex items-start justify-between gap-3">
              <div className="space-y-1">
                {quickViewCard.category && (
                  <span className="awb-badge-accent px-2.5 py-0.5 text-[11px] font-semibold">
                    {quickViewCard.category}
                  </span>
                )}
                <h4 className="font-heading text-xl font-bold text-awb-text">
                  {quickViewCard.title}
                </h4>
              </div>
              <button
                type="button"
                onClick={() => setQuickViewCard(null)}
                className="border border-awb-border px-3 py-1 text-xs font-semibold text-awb-text"
                style={{ borderRadius: "var(--awb-radius)" }}
              >
                {t(spec, locale, "close_label")}
              </button>
            </div>

            {quickViewCard.media.length > 0 && (
              <div
                className={
                  quickViewCard.media.length === 1
                    ? "grid grid-cols-1 gap-3"
                    : "grid gap-3 sm:grid-cols-2"
                }
              >
                {quickViewCard.media.map((m) => (
                  <div
                    key={m.assetId}
                    className="overflow-hidden border border-awb-border"
                    style={{ borderRadius: "var(--awb-radius)" }}
                  >
                    {m.isVideo ? (
                      <video controls className="aspect-[16/10] w-full object-cover">
                        <source src={m.src} type={m.mimeType} />
                      </video>
                    ) : (
                      <img
                        src={m.src}
                        alt={m.alt}
                        className="aspect-[16/10] w-full object-cover"
                      />
                    )}
                  </div>
                ))}
              </div>
            )}

            {quickViewCard.summary && (
              <p className="text-sm font-medium text-awb-text">
                {quickViewCard.summary}
              </p>
            )}
            {quickViewCard.description && (
              <MarkdownBlocksView
                markdown={quickViewCard.description}
                preserveLineBreaks
                className="awb-markdown space-y-2.5 text-sm leading-relaxed text-awb-muted"
              />
            )}

            {quickViewCard.attributes.length > 0 && (
              <dl className="grid gap-2 sm:grid-cols-2">
                {quickViewCard.attributes.map((attr) => (
                  <div
                    key={attr.key}
                    className="border border-awb-border bg-awb-bg p-2.5 text-xs"
                    style={{ borderRadius: "var(--awb-radius)" }}
                  >
                    <dt className="font-semibold text-awb-muted">{attr.label}</dt>
                    <dd className="mt-0.5 font-medium text-awb-text">{attr.value}</dd>
                  </div>
                ))}
              </dl>
            )}

            {(onEvaluateCard || onAskRagCard || quickViewCard.url) && (
              <div className="flex flex-wrap items-center gap-2 border-t border-awb-border pt-4">
                {onEvaluateCard && (
                  <button
                    type="button"
                    onClick={() => {
                      onEvaluateCard(formatCardSummary(quickViewCard));
                      setQuickViewCard(null);
                    }}
                    className="awb-btn-primary px-4 py-2 text-xs font-semibold"
                  >
                    {t(spec, locale, "evaluate_in_widget")}
                  </button>
                )}
                {onAskRagCard && (
                  <button
                    type="button"
                    onClick={() => {
                      onAskRagCard(formatCardSummary(quickViewCard));
                      setQuickViewCard(null);
                    }}
                    className="border border-awb-border px-4 py-2 text-xs font-semibold text-awb-text"
                    style={{ borderRadius: "var(--awb-radius)" }}
                  >
                    {t(spec, locale, "ask_in_rag")}
                  </button>
                )}
                {quickViewCard.url && (
                  <a
                    href={quickViewCard.url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="ml-auto inline-flex items-center gap-1.5 border border-awb-border bg-awb-bg px-3.5 py-1.5 text-xs font-semibold text-awb-text transition hover:border-awb-primary hover:text-awb-primary"
                    style={{ borderRadius: "999px" }}
                  >
                    <span>{formatCatalogLinkLabel(quickViewCard.url, locale)}</span>
                    <svg
                      aria-hidden="true"
                      viewBox="0 0 16 16"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="1.75"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      className="h-3 w-3 shrink-0 opacity-80"
                    >
                      <path d="M5 11L11 5" />
                      <path d="M6 5h5v5" />
                    </svg>
                  </a>
                )}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
