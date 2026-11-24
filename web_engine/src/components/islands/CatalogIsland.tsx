import { useMemo, useState } from "react";
import type { LocaleCode, MediaAssetRef, SiteSpec } from "../../types/openapi.ts";
import { t } from "../../lib/i18n.ts";

export interface CatalogIslandProps {
  siteId: string;
  collectionName: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  items: Record<string, unknown>[];
  mediaCatalogue?: MediaAssetRef[];
  cdnBaseUrl?: string;
}

function resolveItemMediaUrl(
  rawUrl: unknown,
  cdnBaseUrl?: string,
): string | null {
  if (typeof rawUrl !== "string" || !rawUrl.trim()) {
    return null;
  }
  const trimmed = rawUrl.trim();
  if (
    trimmed.startsWith("https://") ||
    trimmed.startsWith("http://") ||
    trimmed.startsWith("data:")
  ) {
    return trimmed;
  }
  if (cdnBaseUrl) {
    return `${cdnBaseUrl.replace(/\/$/, "")}/${trimmed.replace(/^\//, "")}`;
  }
  return trimmed;
}

export function CatalogIsland({
  collectionName,
  title,
  locale,
  spec,
  items,
  cdnBaseUrl,
}: CatalogIslandProps) {
  const [selectedTag, setSelectedTag] = useState<string>("all");
  const [query, setQuery] = useState<string>("");

  const allTags = useMemo(() => {
    const tagSet = new Set<string>();
    for (const item of items) {
      const tags = Array.isArray(item.tags) ? item.tags : [];
      for (const tg of tags) {
        if (typeof tg === "string" && tg.trim()) {
          tagSet.add(tg.trim());
        }
      }
    }
    return Array.from(tagSet);
  }, [items]);

  const filteredItems = useMemo(() => {
    const q = query.trim().toLowerCase();
    return items.filter((item) => {
      const tags = Array.isArray(item.tags)
        ? item.tags.map((tg) => String(tg).toLowerCase())
        : [];
      if (selectedTag !== "all" && !tags.includes(selectedTag.toLowerCase())) {
        return false;
      }
      if (!q) {
        return true;
      }
      const haystack = [
        item.title,
        item.name,
        item.summary,
        item.description,
        ...tags,
      ]
        .map((v) => String(v ?? "").toLowerCase())
        .join(" ");
      return haystack.includes(q);
    });
  }, [items, selectedTag, query]);

  return (
    <section className="space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-2.5">
          <h3 className="text-xl font-bold">{title}</h3>
          <span className="awb-badge-accent px-2.5 py-0.5 text-xs font-medium">
            {t(spec, locale, "zero_token_badge")}
          </span>
        </div>

        <input
          type="search"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          placeholder={locale === "es" ? "Buscar en catálogo..." : "Search catalog..."}
          aria-label="Search catalog"
          className="border border-awb-border bg-awb-bg px-3 py-1.5 text-sm text-awb-text placeholder:text-awb-muted focus:outline-none focus:ring-2 focus:ring-awb-primary"
          style={{ borderRadius: "var(--awb-radius)" }}
        />
      </div>

      {allTags.length > 0 && (
        <div className="flex flex-wrap gap-2">
          <button
            type="button"
            onClick={() => setSelectedTag("all")}
            className={`px-3 py-1 text-xs font-medium transition ${
              selectedTag === "all"
                ? "bg-awb-primary text-white"
                : "border border-awb-border text-awb-muted hover:text-awb-text"
            }`}
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            {t(spec, locale, "filter_all")}
          </button>
          {allTags.map((tag) => (
            <button
              key={tag}
              type="button"
              onClick={() => setSelectedTag(tag)}
              className={`px-3 py-1 text-xs font-medium transition ${
                selectedTag === tag
                  ? "bg-awb-primary text-white"
                  : "border border-awb-border text-awb-muted hover:text-awb-text"
              }`}
              style={{ borderRadius: "var(--awb-radius)" }}
            >
              #{tag}
            </button>
          ))}
        </div>
      )}

      {filteredItems.length === 0 ? (
        <p className="awb-surface-card p-6 text-sm text-awb-muted">
          {t(spec, locale, "empty_collection")} ({collectionName})
        </p>
      ) : (
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {filteredItems.map((item, idx) => {
            const itemTitle = String(item.title ?? item.name ?? item.id ?? `Item ${idx + 1}`);
            const itemSummary = String(item.summary ?? item.description ?? "");
            const tags = Array.isArray(item.tags) ? item.tags.map(String) : [];
            const mediaUrl = resolveItemMediaUrl(item.media_url, cdnBaseUrl);
            const mediaMime = String(item.media_type ?? item.media_mime_type ?? "").toLowerCase();
            const isVideo =
              mediaMime.startsWith("video/") ||
              (mediaUrl !== null && /\.(mp4|webm|mov|m4v)(\?|$)/i.test(mediaUrl));
            const linkUrl = typeof item.link_url === "string"
              ? item.link_url
              : typeof item.url === "string"
                ? item.url
                : null;

            return (
              <article
                key={String(item.id ?? `${collectionName}-${idx}`)}
                className="awb-surface-card flex flex-col justify-between gap-3 overflow-hidden p-4 transition hover:-translate-y-0.5"
              >
                <div className="space-y-3">
                  {mediaUrl && (
                    isVideo ? (
                      <video
                        controls
                        preload="metadata"
                        src={mediaUrl}
                        className="aspect-video w-full bg-black object-cover"
                        style={{ borderRadius: "var(--awb-radius)" }}
                      />
                    ) : (
                      <img
                        src={mediaUrl}
                        alt={String(item.media_alt ?? itemTitle)}
                        loading="lazy"
                        className="aspect-video w-full object-cover"
                        style={{ borderRadius: "var(--awb-radius)" }}
                      />
                    )
                  )}
                  <h4 className="text-base font-semibold">{itemTitle}</h4>
                  {itemSummary && (
                    <p className="text-sm text-awb-muted">{itemSummary}</p>
                  )}
                </div>

                <div className="space-y-2 pt-2">
                  {tags.length > 0 && (
                    <div className="flex flex-wrap gap-1.5">
                      {tags.map((tg) => (
                        <span
                          key={tg}
                          className="awb-badge-accent px-2 py-0.5 text-[11px] font-medium"
                        >
                          {tg}
                        </span>
                      ))}
                    </div>
                  )}
                  {linkUrl && linkUrl.startsWith("http") && (
                    <a
                      href={linkUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="inline-block text-xs font-semibold text-awb-accent underline underline-offset-4"
                    >
                      {locale === "es" ? "Ver detalle →" : "Open link →"}
                    </a>
                  )}
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
