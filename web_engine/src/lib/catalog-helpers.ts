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
  const title = asCleanString(item.title) ?? asCleanString(item.name);
  const rawAttrs =
    item.attributes && typeof item.attributes === "object"
      ? (item.attributes as Record<string, unknown>)
      : null;
  const category =
    asCleanString(item.category) ??
    (rawAttrs ? asCleanString(rawAttrs.category) : null);
  const summary = asCleanString(item.summary);
  const description = asCleanString(item.description);
  const url = isSafeHttpUrl(item.url)
    ? item.url.trim()
    : isSafeHttpUrl(item.link_url)
      ? item.link_url.trim()
      : null;

  const tags = Array.isArray(item.tags)
    ? item.tags.map((t) => String(t).trim()).filter(Boolean)
    : [];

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
    const alt = asset
      ? (locale === "es"
          ? asset.alt_text_es || asset.alt_text_en
          : asset.alt_text_en || asset.alt_text_es) ||
        title ||
        assetId
      : title || assetId;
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
): string[] {
  const catSet = new Set<string>();
  for (const item of items) {
    const rawAttrs =
      item.attributes && typeof item.attributes === "object"
        ? (item.attributes as Record<string, unknown>)
        : null;
    const cat =
      asCleanString(item.category) ??
      (rawAttrs ? asCleanString(rawAttrs.category) : null);
    if (cat) catSet.add(cat);
  }
  return Array.from(catSet).sort((a, b) => a.localeCompare(b));
}

export function collectAvailableTags(
  items: Record<string, unknown>[],
): string[] {
  const tagSet = new Set<string>();
  for (const item of items) {
    if (!Array.isArray(item.tags)) continue;
    for (const raw of item.tags) {
      const val = String(raw).trim();
      if (val) tagSet.add(val);
    }
  }
  return Array.from(tagSet).sort((a, b) => a.localeCompare(b));
}

export function filterCatalogItems(
  items: Record<string, unknown>[],
  query: { category?: string; tag?: string; searchTerm?: string },
): Record<string, unknown>[] {
  const catNeedle = (query.category ?? "").trim().toLowerCase();
  const tagNeedle = (query.tag ?? "").trim().toLowerCase();
  const searchNeedle = (query.searchTerm ?? "").trim().toLowerCase();

  return items.filter((item) => {
    const rawAttrs =
      item.attributes && typeof item.attributes === "object"
        ? (item.attributes as Record<string, unknown>)
        : null;
    const itemCat = (
      asCleanString(item.category) ??
      (rawAttrs ? asCleanString(rawAttrs.category) : null) ??
      ""
    ).toLowerCase();

    if (catNeedle && itemCat !== catNeedle) {
      return false;
    }

    if (tagNeedle) {
      const tags = Array.isArray(item.tags)
        ? item.tags.map((v) => String(v).trim().toLowerCase())
        : [];
      if (!tags.includes(tagNeedle)) {
        return false;
      }
    }

    if (!searchNeedle) {
      return true;
    }

    const titleText = String(item.title ?? item.name ?? "").toLowerCase();
    const summaryText = String(item.summary ?? "").toLowerCase();
    const descText = String(item.description ?? "").toLowerCase();
    const tagsText = Array.isArray(item.tags)
      ? item.tags.map((v) => String(v).toLowerCase()).join(" ")
      : "";
    const attrsText =
      item.attributes && typeof item.attributes === "object"
        ? Object.entries(item.attributes as Record<string, unknown>)
            .map(([k, v]) => `${k} ${String(v ?? "")}`)
            .join(" ")
            .toLowerCase()
        : "";

    return (
      titleText.includes(searchNeedle) ||
      itemCat.includes(searchNeedle) ||
      summaryText.includes(searchNeedle) ||
      descText.includes(searchNeedle) ||
      tagsText.includes(searchNeedle) ||
      attrsText.includes(searchNeedle)
    );
  });
}
