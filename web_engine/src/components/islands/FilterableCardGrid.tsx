import { useMemo, useState } from "react";
import type { LocaleCode, SiteSpec } from "../../types/openapi.ts";
import { DataPlaneClient } from "../../lib/api-client.ts";
import { t } from "../../lib/i18n.ts";

export interface FilterableCardGridProps {
  siteId: string;
  collectionName: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  initialItems: Record<string, unknown>[];
  apiBaseUrl: string;
}

export function FilterableCardGrid({
  siteId,
  collectionName,
  title,
  locale,
  spec,
  initialItems,
  apiBaseUrl,
}: FilterableCardGridProps) {
  const [items, setItems] = useState<Record<string, unknown>[]>(initialItems);
  const [selectedTag, setSelectedTag] = useState<string>("");
  const [searchTerm, setSearchTerm] = useState<string>("");
  const [loading, setLoading] = useState<boolean>(false);

  const availableTags = useMemo(() => {
    const tagSet = new Set<string>();
    for (const item of initialItems) {
      if (Array.isArray(item.tags)) {
        for (const tag of item.tags) {
          const val = String(tag).trim();
          if (val) tagSet.add(val);
        }
      }
    }
    return Array.from(tagSet);
  }, [initialItems]);

  const handleTagFilter = async (tag: string) => {
    setSelectedTag(tag);
    setLoading(true);
    try {
      const client = new DataPlaneClient({ baseUrl: apiBaseUrl, allowFallback: true });
      const res = await client.fetchSiteCollection(siteId, collectionName, {
        tag: tag || undefined,
        limit: 50,
      });
      setItems(res.items);
    } finally {
      setLoading(false);
    }
  };

  const visibleItems = useMemo(() => {
    const query = searchTerm.trim().toLowerCase();
    if (!query) return items;
    return items.filter((item) => {
      const titleText = String(item.title ?? "").toLowerCase();
      const summaryText = String(item.summary ?? "").toLowerCase();
      const tagsText = Array.isArray(item.tags)
        ? item.tags.map((v) => String(v).toLowerCase()).join(" ")
        : "";
      return (
        titleText.includes(query) ||
        summaryText.includes(query) ||
        tagsText.includes(query)
      );
    });
  }, [items, searchTerm]);

  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-2">
          <h3 className="text-lg font-semibold">{title}</h3>
          <span className="refero-badge-accent px-2.5 py-0.5 text-xs font-medium">
            {t(spec, locale, "zero_tokens_badge")}
          </span>
        </div>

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
            className={`px-2.5 py-1 text-xs font-medium ${
              selectedTag === ""
                ? "bg-refero-primary text-white"
                : "border border-refero-border text-refero-muted hover:text-refero-text"
            }`}
            style={{ borderRadius: "var(--refero-radius)" }}
          >
            {t(spec, locale, "all_tags")}
          </button>
          {availableTags.map((tag) => (
            <button
              key={tag}
              type="button"
              aria-pressed={selectedTag === tag}
              onClick={() => void handleTagFilter(tag)}
              className={`px-2.5 py-1 text-xs font-medium ${
                selectedTag === tag
                  ? "bg-refero-primary text-white"
                  : "border border-refero-border text-refero-muted hover:text-refero-text"
              }`}
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              #{tag}
            </button>
          ))}
        </div>
      )}

      {loading ? (
        <p className="text-sm text-refero-muted">Loading {collectionName}...</p>
      ) : visibleItems.length === 0 ? (
        <p className="refero-surface-card p-6 text-sm text-refero-muted">
          {t(spec, locale, "no_items")}
        </p>
      ) : (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {visibleItems.map((item, idx) => {
            const itemTitle = String(item.title ?? `Item ${idx + 1}`);
            const itemSummary = String(item.summary ?? "");
            const itemUrl = typeof item.url === "string" ? item.url : null;
            const tags = Array.isArray(item.tags) ? item.tags.map(String) : [];
            const stars = typeof item.stars === "number" ? item.stars : null;
            return (
              <article
                key={String(item.id ?? `${itemTitle}-${idx}`)}
                className="refero-surface-card flex flex-col justify-between p-5 transition hover:-translate-y-0.5"
              >
                <div>
                  <div className="mb-2 flex items-start justify-between gap-2">
                    <h4 className="text-base font-semibold leading-snug">{itemTitle}</h4>
                    {stars !== null && (
                      <span className="text-xs font-mono text-refero-accent">★ {stars}</span>
                    )}
                  </div>
                  <p className="text-sm text-refero-muted">{itemSummary}</p>
                </div>
                <div className="mt-4 flex flex-wrap items-center justify-between gap-2">
                  <div className="flex flex-wrap gap-1.5">
                    {tags.map((tag) => (
                      <span
                        key={tag}
                        className="refero-badge-accent px-2 py-0.5 text-[11px] font-medium"
                      >
                        {tag}
                      </span>
                    ))}
                  </div>
                  {itemUrl && (
                    <a
                      href={itemUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="text-xs font-semibold text-refero-accent underline underline-offset-4"
                    >
                      URL →
                    </a>
                  )}
                </div>
              </article>
            );
          })}
        </div>
      )}
    </div>
  );
}
