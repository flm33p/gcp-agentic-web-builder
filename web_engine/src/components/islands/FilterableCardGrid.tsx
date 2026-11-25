import { useEffect, useMemo, useState } from "react";
import type { LocaleCode, SiteSpec } from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import {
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
  const [selectedTag, setSelectedTag] = useState<string>("");
  const [searchTerm, setSearchTerm] = useState<string>("");
  const [activeMediaByCard, setActiveMediaByCard] = useState<
    Record<string, number>
  >({});

  useEffect(() => {
    setCachedAllItems(initialItems);
    setItems(initialItems);
  }, [initialItems]);

  const availableTags = useMemo(
    () => collectAvailableTags(cachedAllItems),
    [cachedAllItems],
  );

  const handleTagFilter = async (tag: string) => {
    setSelectedTag(tag);
    // Apply instant local filter so cards never flash empty even if offline/throttled
    const localFiltered = filterCatalogItems(cachedAllItems, { tag });
    setItems(localFiltered);

    try {
      const client = new DataPlaneClient({ baseUrl: "", allowFallback: false });
      const res = await client.fetchSiteCollection(siteId, collectionName, {
        tag: tag || undefined,
        limit: 50,
        throwOnError: true,
      });
      if (Array.isArray(res.items)) {
        if (!tag) {
          setCachedAllItems(res.items);
          setItems(res.items);
        } else if (res.items.length > 0 || localFiltered.length === 0) {
          setItems(res.items);
        }
      }
    } catch {
      // Keep stable localFiltered items on transient backend/network errors
    }
  };

  const visibleItems = useMemo(
    () => filterCatalogItems(items, { searchTerm }),
    [items, searchTerm],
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
          className="border border-refero-border bg-refero-bg px-3 py-1.5 text-sm text-refero-text placeholder:text-refero-muted focus:outline-none focus:ring-2 focus:ring-refero-primary"
          style={{ borderRadius: "var(--refero-radius)" }}
        />
      </div>

      {availableTags.length > 0 && (
        <div className="flex flex-wrap gap-2">
          <button
            type="button"
            aria-pressed={selectedTag === ""}
            onClick={() => void handleTagFilter("")}
            className={`border px-2.5 py-1 text-xs font-medium transition ${
              selectedTag === ""
                ? "refero-pill-active font-semibold"
                : "border-refero-border text-refero-text/80 hover:text-refero-text"
            }`}
            style={
              selectedTag === ""
                ? {
                    backgroundColor: "var(--refero-active-bg)",
                    color: "var(--refero-active-text)",
                    borderColor: "var(--refero-active-bg)",
                    borderRadius: "var(--refero-radius)",
                  }
                : { borderRadius: "var(--refero-radius)" }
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
                onClick={() => void handleTagFilter(tag)}
                className={`border px-2.5 py-1 text-xs font-medium transition ${
                  active
                    ? "refero-pill-active font-semibold"
                    : "border-refero-border text-refero-text/80 hover:text-refero-text"
                }`}
                style={
                  active
                    ? {
                        backgroundColor: "var(--refero-active-bg)",
                        color: "var(--refero-active-text)",
                        borderColor: "var(--refero-active-bg)",
                        borderRadius: "var(--refero-radius)",
                      }
                    : { borderRadius: "var(--refero-radius)" }
                }
              >
                #{tag}
              </button>
            );
          })}
        </div>
      )}

      {cards.length === 0 ? (
        <p className="refero-surface-card p-6 text-sm text-refero-muted">
          {t(spec, locale, "no_items")}
        </p>
      ) : (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {cards.map((card) => {
            const activeMediaIdx = Math.min(
              activeMediaByCard[card.id] ?? 0,
              Math.max(0, card.media.length - 1),
            );
            const activeMedia = card.media[activeMediaIdx];

            return (
              <article
                key={card.id}
                className="refero-surface-card flex flex-col justify-between overflow-hidden p-5 transition hover:-translate-y-0.5"
              >
                <div className="space-y-3">
                  {activeMedia && (
                    <div className="space-y-2">
                      {activeMedia.isVideo ? (
                        <video
                          controls
                          preload="metadata"
                          className="h-44 w-full bg-black/25 object-cover"
                          style={{ borderRadius: "var(--refero-radius)" }}
                        >
                          <source
                            src={activeMedia.src}
                            type={activeMedia.mimeType}
                          />
                        </video>
                      ) : (
                        <img
                          src={activeMedia.src}
                          alt={activeMedia.alt}
                          loading="lazy"
                          className="h-44 w-full object-cover"
                          style={{ borderRadius: "var(--refero-radius)" }}
                        />
                      )}

                      {card.media.length > 1 && (
                        <div className="flex flex-wrap gap-1.5">
                          {card.media.map((m, mIdx) => (
                            <button
                              key={m.assetId}
                              type="button"
                              aria-pressed={mIdx === activeMediaIdx}
                              onClick={() =>
                                setActiveMediaByCard((prev) => ({
                                  ...prev,
                                  [card.id]: mIdx,
                                }))
                              }
                              className={`border px-2 py-0.5 text-[11px] font-medium ${
                                mIdx === activeMediaIdx
                                  ? "refero-pill-active"
                                  : "border-refero-border text-refero-muted"
                              }`}
                              style={
                                mIdx === activeMediaIdx
                                  ? {
                                      backgroundColor: "var(--refero-active-bg)",
                                      color: "var(--refero-active-text)",
                                      borderColor: "var(--refero-active-bg)",
                                      borderRadius: "var(--refero-radius)",
                                    }
                                  : { borderRadius: "var(--refero-radius)" }
                              }
                            >
                              {mIdx + 1}
                            </button>
                          ))}
                        </div>
                      )}
                    </div>
                  )}

                  {card.title && (
                    <h4 className="text-base font-semibold leading-snug">
                      {card.title}
                    </h4>
                  )}

                  {card.summary && (
                    <p className="text-sm text-refero-muted">{card.summary}</p>
                  )}

                  {card.description && card.description !== card.summary && (
                    <p className="text-xs leading-relaxed text-refero-text/85">
                      {card.description}
                    </p>
                  )}

                  {card.attributes.length > 0 && (
                    <dl className="flex flex-wrap gap-2 pt-1">
                      {card.attributes.map((attr) => (
                        <div
                          key={attr.key}
                          className="border border-refero-border bg-refero-bg/50 px-2 py-0.5 text-[11px]"
                          style={{ borderRadius: "var(--refero-radius)" }}
                        >
                          <dt className="inline font-semibold text-refero-muted">
                            {attr.label}:{" "}
                          </dt>
                          <dd className="inline font-medium text-refero-text">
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
                          className="refero-badge-accent px-2 py-0.5 text-[11px] font-medium"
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
                        className="text-xs font-semibold text-refero-accent underline underline-offset-4"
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
