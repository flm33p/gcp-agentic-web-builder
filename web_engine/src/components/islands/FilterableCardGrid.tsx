import { useEffect, useMemo, useState } from "react";
import type { LocaleCode, SiteSpec } from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import {
  collectAvailableCategories,
  collectAvailableTags,
  filterCatalogItems,
  normalizeCatalogCard,
} from "../../lib/catalog-helpers.ts";
import { t } from "../../lib/i18n.ts";

export interface FilterableCardGridProps {
  siteId: string;
  collectionName: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  initialItems: Record<string, unknown>[];
}

export function FilterableCardGrid({
  siteId,
  collectionName,
  title,
  locale,
  spec,
  initialItems,
}: FilterableCardGridProps) {
  const [cachedAllItems, setCachedAllItems] =
    useState<Record<string, unknown>[]>(initialItems);
  const [items, setItems] = useState<Record<string, unknown>[]>(initialItems);
  const [selectedCategory, setSelectedCategory] = useState<string>("");
  const [selectedTag, setSelectedTag] = useState<string>("");
  const [searchTerm, setSearchTerm] = useState<string>("");
  const [activeMediaByCard, setActiveMediaByCard] = useState<
    Record<string, number>
  >({});

  useEffect(() => {
    setCachedAllItems(initialItems);
    setItems(initialItems);
  }, [initialItems]);

  const availableCategories = useMemo(
    () => collectAvailableCategories(cachedAllItems),
    [cachedAllItems],
  );
  const availableTags = useMemo(
    () => collectAvailableTags(cachedAllItems),
    [cachedAllItems],
  );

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
      }),
    [items, selectedCategory, selectedTag, searchTerm],
  );

  const cards = useMemo(
    () =>
      visibleItems.map((item, idx) =>
        normalizeCatalogCard(item, spec, siteId, locale, idx),
      ),
    [visibleItems, spec, siteId, locale],
  );

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        {title ? <h3 className="text-lg font-semibold">{title}</h3> : <div />}

        <input
          type="search"
          value={searchTerm}
          onChange={(e) => setSearchTerm(e.target.value)}
          placeholder={t(spec, locale, "search_placeholder")}
          aria-label={t(spec, locale, "search_placeholder")}
          className="border border-awb-border bg-awb-bg px-3 py-1.5 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
          style={{ borderRadius: "var(--awb-radius)" }}
        />
      </div>

      {availableCategories.length > 0 && (
        <div className="flex flex-wrap items-center gap-2">
          <span className="text-[11px] font-semibold uppercase tracking-wide text-awb-muted">
            {t(spec, locale, "category_label")}:
          </span>
          <button
            type="button"
            aria-pressed={selectedCategory === ""}
            onClick={() => void applyCombinedFilter("", selectedTag)}
            className={`border px-2.5 py-1 text-xs font-medium transition ${
              selectedCategory === ""
                ? "awb-pill-active font-semibold"
                : "border-awb-border text-awb-text/80 hover:text-awb-text"
            }`}
            style={
              selectedCategory === ""
                ? {
                    backgroundColor: "var(--awb-active-bg)",
                    color: "var(--awb-active-text)",
                    borderColor: "var(--awb-active-bg)",
                    borderRadius: "var(--awb-radius)",
                  }
                : { borderRadius: "var(--awb-radius)" }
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
                className={`border px-2.5 py-1 text-xs font-medium transition ${
                  active
                    ? "awb-pill-active font-semibold"
                    : "border-awb-border text-awb-text/80 hover:text-awb-text"
                }`}
                style={
                  active
                    ? {
                        backgroundColor: "var(--awb-active-bg)",
                        color: "var(--awb-active-text)",
                        borderColor: "var(--awb-active-bg)",
                        borderRadius: "var(--awb-radius)",
                      }
                    : { borderRadius: "var(--awb-radius)" }
                }
              >
                {cat}
              </button>
            );
          })}
        </div>
      )}

      {availableTags.length > 0 && (
        <div className="flex flex-wrap gap-2">
          <button
            type="button"
            aria-pressed={selectedTag === ""}
            onClick={() => void applyCombinedFilter(selectedCategory, "")}
            className={`border px-2.5 py-1 text-xs font-medium transition ${
              selectedTag === ""
                ? "awb-pill-active font-semibold"
                : "border-awb-border text-awb-text/80 hover:text-awb-text"
            }`}
            style={
              selectedTag === ""
                ? {
                    backgroundColor: "var(--awb-active-bg)",
                    color: "var(--awb-active-text)",
                    borderColor: "var(--awb-active-bg)",
                    borderRadius: "var(--awb-radius)",
                  }
                : { borderRadius: "var(--awb-radius)" }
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
                className={`border px-2.5 py-1 text-xs font-medium transition ${
                  active
                    ? "awb-pill-active font-semibold"
                    : "border-awb-border text-awb-text/80 hover:text-awb-text"
                }`}
                style={
                  active
                    ? {
                        backgroundColor: "var(--awb-active-bg)",
                        color: "var(--awb-active-text)",
                        borderColor: "var(--awb-active-bg)",
                        borderRadius: "var(--awb-radius)",
                      }
                    : { borderRadius: "var(--awb-radius)" }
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
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {cards.map((card) => {
            const mediaIndex = activeMediaByCard[card.id] ?? 0;
            const currentMedia = card.media[mediaIndex] ?? card.media[0];
            return (
              <article
                key={card.id}
                className="awb-surface-card flex flex-col justify-between p-5"
              >
                <div className="space-y-3">
                  {currentMedia && (
                    <div className="space-y-1.5">
                      <div
                        className="overflow-hidden border border-awb-border bg-black/20"
                        style={{ borderRadius: "var(--awb-radius)" }}
                      >
                        {currentMedia.isVideo ? (
                          <video
                            controls
                            preload="metadata"
                            className="h-44 w-full object-cover"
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
                            className="h-44 w-full object-cover"
                          />
                        )}
                      </div>
                      {card.media.length > 1 && (
                        <div className="flex items-center justify-center gap-1.5">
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

                  {card.category && (
                    <div>
                      <span className="inline-block rounded-full border border-awb-border bg-awb-bg/70 px-2.5 py-0.5 text-[11px] font-semibold text-awb-primary">
                        {card.category}
                      </span>
                    </div>
                  )}

                  {card.title && (
                    <h4 className="text-base font-semibold leading-snug">
                      {card.title}
                    </h4>
                  )}

                  {card.summary && (
                    <p className="text-sm text-awb-muted">{card.summary}</p>
                  )}

                  {card.description && card.description !== card.summary && (
                    <p className="text-xs leading-relaxed text-awb-text/85">
                      {card.description}
                    </p>
                  )}

                  {card.attributes.length > 0 && (
                    <dl className="flex flex-wrap gap-2 pt-1">
                      {card.attributes.map((attr) => (
                        <div
                          key={attr.key}
                          className="border border-awb-border bg-awb-bg/50 px-2 py-0.5 text-[11px]"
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

                {(card.tags.length > 0 || card.url) && (
                  <div className="mt-4 flex flex-wrap items-center justify-between gap-2">
                    <div className="flex flex-wrap gap-1.5">
                      {card.tags.map((tag) => (
                        <span
                          key={tag}
                          className="awb-badge-accent px-2 py-0.5 text-[11px] font-medium"
                        >
                          {tag}
                        </span>
                      ))}
                    </div>
                    {card.url && (
                      <a
                        href={card.url}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="text-xs font-semibold text-awb-accent underline underline-offset-4"
                      >
                        URL →
                      </a>
                    )}
                  </div>
                )}
              </article>
            );
          })}
        </div>
      )}
    </div>
  );
}
