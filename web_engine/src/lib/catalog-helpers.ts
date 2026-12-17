import type { LocaleCode, MediaAssetRef, SiteSpec } from "../types/openapi.ts";
import { resolveMediaProxyUrl, resolveSiteMediaUrl } from "./api-client.ts";
import { humanizeIdentifier } from "./evaluator-helpers.ts";

export interface CatalogCardMedia {
  assetId: string;
  src: string;
  mimeType: string;
  isVideo: boolean;
  alt: string;
}

export interface NormalizedCatalogCard {
  id: string;
  title: string | null;
  category: string | null;
  summary: string | null;
  description: string | null;
  url: string | null;
  tags: string[];
  media: CatalogCardMedia[];
  attributes: Array<{ key: string; label: string; value: string }>;
}

const RESERVED_ITEM_KEYS = new Set([
  "id",
  "item_id",
  "section_id",
  "collection_name",
  "title",
  "name",
  "category",
  "summary",
  "description",
  "url",
  "link_url",
  "tags",
  "media_asset_ids",
  "attributes",
  "translations",
  "manually_edited",
  "updated_at",
  "embedding",
  "source_id",
  "image_url",
  "media_url",
  "media_type",
]);

function isSafeHttpUrl(raw: unknown): raw is string {
  if (typeof raw !== "string") return false;
  const trimmed = raw.trim();
  return trimmed.startsWith("https://") || trimmed.startsWith("http://");
}

function isSafeCatalogMediaSource(raw: unknown): raw is string {
  if (typeof raw !== "string") return false;
  const trimmed = raw.trim();
  if (!trimmed) return false;
  if (trimmed.startsWith("/api/sites/") || trimmed.startsWith("/api/v1/sites/")) {
    return true;
  }
  return (
    (trimmed.startsWith("https://") || trimmed.startsWith("http://")) &&
    !trimmed.includes("storage.googleapis.com")
  );
}

function asCleanString(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  const trimmed = raw.trim();
  return trimmed ? trimmed : null;
}

function isRawFilenameAlt(raw: string): boolean {
  const t = raw.trim();
  if (!t) return true;
  return (
    /^(?:captura\s+de\s+pantalla|screenshot|img[-_ ]?\d|dsc[-_ ]?\d)/i.test(t) ||
    /\.(?:png|jpe?g|webp|gif|svg|mp4|webm|mov)$/i.test(t)
  );
}

function getItemTranslationMap(
  item: Record<string, unknown>,
  locale?: LocaleCode,
): Record<string, unknown> | null {
  if (!locale) return null;
  const rawTr = item.translations;
  if (!rawTr || typeof rawTr !== "object" || Array.isArray(rawTr)) return null;
  const locObj = (rawTr as Record<string, unknown>)[locale];
  if (!locObj || typeof locObj !== "object" || Array.isArray(locObj)) return null;
  return locObj as Record<string, unknown>;
}

function resolveLocalizedItemFields(
  item: Record<string, unknown>,
  locale?: LocaleCode,
): {
  title: string | null;
  category: string | null;
  summary: string | null;
  description: string | null;
  tags: string[];
} {
  const tr = getItemTranslationMap(item, locale);
  const rawAttrs =
    item.attributes && typeof item.attributes === "object"
      ? (item.attributes as Record<string, unknown>)
      : null;

  const title =
    (tr ? asCleanString(tr.title) : null) ??
    asCleanString(item.title) ??
    asCleanString(item.name);
  const category =
    (tr ? asCleanString(tr.category) : null) ??
    asCleanString(item.category) ??
    (rawAttrs ? asCleanString(rawAttrs.category) : null);
  const summary =
    (tr ? asCleanString(tr.summary) : null) ?? asCleanString(item.summary);
  const description =
    (tr ? asCleanString(tr.description) : null) ??
    asCleanString(item.description);
  const baseTags = Array.isArray(item.tags)
    ? item.tags.map((t) => String(t).trim()).filter(Boolean)
    : [];
  const trTags =
    tr && Array.isArray(tr.tags)
      ? tr.tags.map((t) => String(t).trim()).filter(Boolean)
      : [];
  const tags = trTags.length > 0 ? trTags : baseTags;

  return { title, category, summary, description, tags };
}

function formatAttributeValue(val: unknown): string | null {
  if (val === null || val === undefined) return null;
  if (typeof val === "string") {
    const t = val.trim();
    return t ? t : null;
  }
  if (typeof val === "number") {
    return Number.isFinite(val) ? String(val) : null;
  }
  if (typeof val === "boolean") {
    return val ? "Yes" : "No";
  }
  if (Array.isArray(val)) {
    const joined = val.map((v) => String(v).trim()).filter(Boolean).join(", ");
    return joined || null;
  }
  return null;
}

export function normalizeCatalogCard(
  item: Record<string, unknown>,
  spec: Pick<SiteSpec, "media_catalogue">,
  siteId: string,
  locale: LocaleCode,
  fallbackIndex = 0,
): NormalizedCatalogCard {
  const id =
    asCleanString(item.item_id) ??
    asCleanString(item.id) ??
    `card-${fallbackIndex + 1}`;
  const { title, category, summary, description, tags } =
    resolveLocalizedItemFields(item, locale);
  const url = isSafeHttpUrl(item.url)
    ? item.url.trim()
    : isSafeHttpUrl(item.link_url)
      ? item.link_url.trim()
      : null;

  const assetById = new Map<string, MediaAssetRef>();
  for (const asset of spec.media_catalogue ?? []) {
    assetById.set(asset.asset_id, asset);
  }

  const media: CatalogCardMedia[] = [];
  const seenAssets = new Set<string>();
  const seenSrcs = new Set<string>();
  const rawMediaIds = Array.isArray(item.media_asset_ids)
    ? item.media_asset_ids.map((m) => String(m).trim()).filter(Boolean)
    : [];

  for (const assetId of rawMediaIds) {
    if (seenAssets.has(assetId)) continue;
    seenAssets.add(assetId);
    const asset = assetById.get(assetId);
    const mimeType = asset?.mime_type ?? "image/webp";
    const isVideo = mimeType.toLowerCase().startsWith("video/");
    const rawAlt = asset
      ? (locale === "es"
          ? asset.alt_text_es || asset.alt_text_en
          : asset.alt_text_en || asset.alt_text_es) || ""
      : "";
    const alt =
      (rawAlt && !isRawFilenameAlt(rawAlt) ? rawAlt : null) ??
      title ??
      assetId;
    const src = asset
      ? resolveMediaProxyUrl(siteId, asset)
      : resolveSiteMediaUrl(siteId, assetId);
    seenSrcs.add(src);
    media.push({ assetId, src, mimeType, isVideo, alt });
  }

  const itemMediaType = asCleanString(item.media_type)?.toLowerCase() ?? "";
  for (const urlField of [item.image_url, item.media_url]) {
    if (isSafeCatalogMediaSource(urlField)) {
      const normalizedSrc = urlField.startsWith("/")
        ? resolveMediaProxyUrl(siteId, urlField)
        : urlField.trim();
      if (!seenAssets.has(normalizedSrc) && !seenSrcs.has(normalizedSrc)) {
        seenAssets.add(normalizedSrc);
        seenSrcs.add(normalizedSrc);
        const lowered = normalizedSrc.toLowerCase();
        const isVideo =
          itemMediaType.startsWith("video/") ||
          lowered.endsWith(".mp4") ||
          lowered.endsWith(".webm") ||
          lowered.endsWith(".mov");
        media.push({
          assetId: normalizedSrc,
          src: normalizedSrc,
          mimeType: isVideo ? itemMediaType || "video/mp4" : itemMediaType || "image/webp",
          isVideo,
          alt: title ?? "",
        });
      }
    }
  }

  const attributes: Array<{ key: string; label: string; value: string }> = [];
  const seenAttrKeys = new Set<string>();

  if (item.attributes && typeof item.attributes === "object" && !Array.isArray(item.attributes)) {
    for (const [k, v] of Object.entries(item.attributes as Record<string, unknown>)) {
      const cleanKey = k.trim();
      const formatted = formatAttributeValue(v);
      if (!cleanKey || !formatted) continue;
      seenAttrKeys.add(cleanKey);
      attributes.push({
        key: cleanKey,
        label: humanizeIdentifier(cleanKey),
        value: formatted,
      });
    }
  }

  for (const [k, v] of Object.entries(item)) {
    if (RESERVED_ITEM_KEYS.has(k) || seenAttrKeys.has(k)) continue;
    const formatted = formatAttributeValue(v);
    if (!formatted) continue;
    seenAttrKeys.add(k);
    attributes.push({
      key: k,
      label: humanizeIdentifier(k),
      value: formatted,
    });
  }

  return {
    id,
    title,
    category,
    summary,
    description,
    url,
    tags,
    media,
    attributes,
  };
}

export function collectAvailableCategories(
  items: Record<string, unknown>[],
  locale?: LocaleCode,
): string[] {
  const catSet = new Set<string>();
  for (const item of items) {
    const { category } = resolveLocalizedItemFields(item, locale);
    if (category) catSet.add(category);
  }
  return Array.from(catSet).sort((a, b) => a.localeCompare(b));
}

export function collectAvailableTags(
  items: Record<string, unknown>[],
  locale?: LocaleCode,
): string[] {
  const tagSet = new Set<string>();
  for (const item of items) {
    const { tags } = resolveLocalizedItemFields(item, locale);
    for (const val of tags) {
      if (val) tagSet.add(val);
    }
  }
  return Array.from(tagSet).sort((a, b) => a.localeCompare(b));
}

export function filterCatalogItems(
  items: Record<string, unknown>[],
  query: {
    category?: string;
    tag?: string;
    searchTerm?: string;
    locale?: LocaleCode;
  },
): Record<string, unknown>[] {
  const catNeedle = (query.category ?? "").trim().toLowerCase();
  const tagNeedle = (query.tag ?? "").trim().toLowerCase();
  const searchNeedle = (query.searchTerm ?? "").trim().toLowerCase();

  return items.filter((item) => {
    const localized = resolveLocalizedItemFields(item, query.locale);
    const rawAttrs =
      item.attributes && typeof item.attributes === "object"
        ? (item.attributes as Record<string, unknown>)
        : null;
    const baseCat = (
      asCleanString(item.category) ??
      (rawAttrs ? asCleanString(rawAttrs.category) : null) ??
      ""
    ).toLowerCase();
    const localizedCat = (localized.category ?? "").toLowerCase();

    const allCats = new Set<string>();
    if (localizedCat) allCats.add(localizedCat);
    if (baseCat) allCats.add(baseCat);
    if (item.translations && typeof item.translations === "object") {
      for (const locObj of Object.values(
        item.translations as Record<string, unknown>,
      )) {
        if (locObj && typeof locObj === "object") {
          const tc = asCleanString((locObj as Record<string, unknown>).category);
          if (tc) allCats.add(tc.toLowerCase());
        }
      }
    }

    if (catNeedle && !allCats.has(catNeedle)) {
      return false;
    }

    if (tagNeedle) {
      const allTags = new Set<string>(
        localized.tags.map((v) => v.toLowerCase()),
      );
      if (Array.isArray(item.tags)) {
        for (const v of item.tags) allTags.add(String(v).trim().toLowerCase());
      }
      if (item.translations && typeof item.translations === "object") {
        for (const locObj of Object.values(
          item.translations as Record<string, unknown>,
        )) {
          if (
            locObj &&
            typeof locObj === "object" &&
            Array.isArray((locObj as Record<string, unknown>).tags)
          ) {
            for (const v of (locObj as Record<string, unknown>).tags as unknown[]) {
              allTags.add(String(v).trim().toLowerCase());
            }
          }
        }
      }
      if (!allTags.has(tagNeedle)) {
        return false;
      }
    }

    if (!searchNeedle) {
      return true;
    }

    const titleText = String(
      localized.title ?? item.title ?? item.name ?? "",
    ).toLowerCase();
    const summaryText = String(
      localized.summary ?? item.summary ?? "",
    ).toLowerCase();
    const descText = String(
      localized.description ?? item.description ?? "",
    ).toLowerCase();
    const tagsText = [
      ...localized.tags,
      ...(Array.isArray(item.tags) ? item.tags.map((v) => String(v)) : []),
    ]
      .join(" ")
      .toLowerCase();
    const attrsText =
      item.attributes && typeof item.attributes === "object"
        ? Object.entries(item.attributes as Record<string, unknown>)
            .map(([k, v]) => `${k} ${String(v ?? "")}`)
            .join(" ")
            .toLowerCase()
        : "";

    return (
      titleText.includes(searchNeedle) ||
      localizedCat.includes(searchNeedle) ||
      baseCat.includes(searchNeedle) ||
      summaryText.includes(searchNeedle) ||
      descText.includes(searchNeedle) ||
      tagsText.includes(searchNeedle) ||
      attrsText.includes(searchNeedle)
    );
  });
}

export type CatalogDetailModalMode = "auto" | "always" | "never";

export function formatCatalogLinkLabel(
  rawUrl: string,
  locale: LocaleCode,
): string {
  const isEs = locale === "es";
  try {
    const parsed = new URL(rawUrl);
    const host = parsed.hostname.toLowerCase().replace(/^www\./, "");
    if (host === "github.com" || host.endsWith(".github.io")) {
      return isEs ? "Ver en GitHub" : "View on GitHub";
    }
    if (host === "gitlab.com") {
      return isEs ? "Ver en GitLab" : "View on GitLab";
    }
    if (host === "linkedin.com" || host.endsWith(".linkedin.com")) {
      return isEs ? "Ver en LinkedIn" : "View on LinkedIn";
    }
    if (host === "youtube.com" || host === "youtu.be") {
      return isEs ? "Ver vídeo" : "Watch video";
    }
    if (
      host === "coursera.org" ||
      host === "credly.com" ||
      host === "udemy.com" ||
      host === "edx.org"
    ) {
      return isEs ? "Ver credencial" : "View credential";
    }
    if (host === "figma.com") {
      return isEs ? "Ver en Figma" : "View in Figma";
    }
    if (host === "npmjs.com" || host === "pypi.org" || host === "pub.dev") {
      return isEs ? "Ver paquete" : "View package";
    }
    if (host === "huggingface.co") {
      return "Hugging Face";
    }
    if (
      host.endsWith(".vercel.app") ||
      host.endsWith(".pages.dev") ||
      host.endsWith(".netlify.app") ||
      host.endsWith(".run.app")
    ) {
      return isEs ? "Ver demo" : "Live demo";
    }
    if (host && host.length <= 24) {
      return host;
    }
  } catch {
    // Fallback to generic label when URL parsing fails
  }
  return isEs ? "Abrir enlace" : "Open link";
}

export function shouldShowCatalogDetailButton(
  card: NormalizedCatalogCard,
  mode: CatalogDetailModalMode = "auto",
): boolean {
  if (mode === "always") return true;
  if (mode === "never") return false;
  if (card.media.length > 1) return true;
  if (card.attributes.length > 4) return true;
  const desc = (card.description ?? "").trim();
  const sum = (card.summary ?? "").trim();
  if (desc && desc !== sum) {
    if (desc.length > 110 || /\n|\*\*|^- |^# /m.test(desc)) {
      return true;
    }
  }
  return false;
}
