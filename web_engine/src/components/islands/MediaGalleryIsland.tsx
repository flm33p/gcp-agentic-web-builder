import type { LocaleCode, MediaAssetRef, SiteSpec } from "../../types/openapi.ts";
import { resolveMediaProxyUrl } from "../../lib/api-client.ts";
import { t } from "../../lib/i18n.ts";

export interface MediaGalleryIslandProps {
  spec: SiteSpec;
  assets: MediaAssetRef[];
  locale: LocaleCode;
  showHeading?: boolean;
}

export function MediaGalleryIsland({
  spec,
  assets,
  locale,
  showHeading = true,
}: MediaGalleryIslandProps) {
  if (assets.length === 0) return null;

  return (
    <div className="space-y-4">
      {showHeading && (
        <h2 className="text-xl font-bold">{t(spec, locale, "media_title")}</h2>
      )}
      <div className="grid gap-4 sm:grid-cols-2">
        {assets.map((asset) => {
          const mediaUrl = resolveMediaProxyUrl(spec.site_id, asset);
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
                  className="max-h-72 w-full bg-black/20 object-cover"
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
              {(asset.alt_text_es || asset.alt_text_en) && (
                <figcaption className="mt-2 text-xs text-refero-muted">
                  {altText}
                </figcaption>
              )}
            </figure>
          );
        })}
      </div>
    </div>
  );
}
