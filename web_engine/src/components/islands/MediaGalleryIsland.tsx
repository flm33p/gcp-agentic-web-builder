import { useEffect, useState } from "react";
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
  const [lightboxAsset, setLightboxAsset] = useState<{
    url: string;
    alt: string;
  } | null>(null);

  useEffect(() => {
    if (!lightboxAsset || typeof document === "undefined") return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        setLightboxAsset(null);
      }
    };
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, [lightboxAsset]);

  if (assets.length === 0) return null;

  return (
    <div className="space-y-4">
      {showHeading && (
        <h2 className="font-heading text-xl font-bold">
          {t(spec, locale, "media_title")}
        </h2>
      )}
      <div className="grid gap-5 sm:grid-cols-2">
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
              className="awb-surface-card overflow-hidden p-3"
            >
              {isVideo ? (
                <video
                  controls
                  preload="metadata"
                  className="aspect-[16/10] w-full bg-black/20 object-cover"
                  style={{ borderRadius: "var(--awb-radius)" }}
                >
                  <source src={mediaUrl} type={asset.mime_type} />
                </video>
              ) : (
                <button
                  type="button"
                  onClick={() => setLightboxAsset({ url: mediaUrl, alt: altText })}
                  className="block w-full cursor-zoom-in overflow-hidden text-left"
                  style={{ borderRadius: "var(--awb-radius)" }}
                >
                  <img
                    src={mediaUrl}
                    alt={altText}
                    loading="lazy"
                    className="aspect-[16/10] w-full object-cover transition duration-200 hover:scale-[1.02]"
                  />
                </button>
              )}
              {(asset.alt_text_es || asset.alt_text_en) && (
                <figcaption className="mt-2.5 text-xs text-awb-muted">
                  {altText}
                </figcaption>
              )}
            </figure>
          );
        })}
      </div>

      {lightboxAsset && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label={lightboxAsset.alt}
          onClick={() => setLightboxAsset(null)}
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm"
        >
          <div
            onClick={(e) => e.stopPropagation()}
            className="relative max-h-[90vh] max-w-4xl overflow-hidden rounded-2xl border border-white/15 bg-zinc-950 p-3"
          >
            <button
              type="button"
              onClick={() => setLightboxAsset(null)}
              className="mb-2 ml-auto block rounded-full border border-white/20 px-3 py-1 text-xs font-semibold text-white hover:bg-white/10"
            >
              {t(spec, locale, "close_label")}
            </button>
            <img
              src={lightboxAsset.url}
              alt={lightboxAsset.alt}
              className="max-h-[78vh] w-auto rounded-xl object-contain"
            />
          </div>
        </div>
      )}
    </div>
  );
}
