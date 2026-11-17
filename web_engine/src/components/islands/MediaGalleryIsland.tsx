import type { LocaleCode, MediaAssetRef, SiteSpec } from "../../types/openapi.ts";
import { resolveMediaCdnUrl } from "../../lib/api-client.ts";
import { t } from "../../lib/i18n.ts";

export interface MediaGalleryIslandProps {
  spec: SiteSpec;
  assets: MediaAssetRef[];
  locale: LocaleCode;
  cdnBaseUrl?: string;
}

export function MediaGalleryIsland({
  spec,
  assets,
  locale,
  cdnBaseUrl,
}: MediaGalleryIslandProps) {
  if (assets.length === 0) return null;

  return (
    <section className="space-y-4">
      <h2 className="text-xl font-bold">{t(spec, locale, "media_title")}</h2>
      <div className="grid gap-4 sm:grid-cols-2">
        {assets.map((asset) => {
          const mediaUrl = resolveMediaCdnUrl(asset, cdnBaseUrl);
          const altText =
            locale === "es"
              ? asset.alt_text_es || asset.alt_text_en || asset.asset_id
              : asset.alt_text_en || asset.alt_text_es || asset.asset_id;
          const isVideo = asset.mime_type.toLowerCase().startsWith("video/");

          return (
            <figure
              key={asset.asset_id}
              className="refero-surface-card overflow-hidden p-3"
            >
              {isVideo ? (
                <video
                  controls
                  preload="metadata"
                  className="w-full"
                  style={{ borderRadius: "var(--refero-radius)" }}
                >
                  <source src={mediaUrl} type={asset.mime_type} />
                </video>
              ) : (
                <img
                  src={mediaUrl}
                  alt={altText}
                  loading="lazy"
                  className="h-56 w-full object-cover"
                  style={{ borderRadius: "var(--refero-radius)" }}
                />
              )}
              <figcaption className="mt-2 flex items-center justify-between text-xs text-refero-muted">
                <span>{altText}</span>
                <span>{Math.round(asset.size_bytes / 1024)} KB</span>
              </figcaption>
            </figure>
          );
        })}
      </div>
    </section>
  );
}
