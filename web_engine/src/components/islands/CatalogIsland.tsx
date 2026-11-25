import type { LocaleCode, SiteSpec } from "../../types/openapi.ts";
import { FilterableCardGrid } from "./FilterableCardGrid.tsx";

export interface CatalogIslandProps {
  siteId: string;
  collectionName: string;
  title: string;
  locale: LocaleCode;
  spec: SiteSpec;
  items: Record<string, unknown>[];
}

export function CatalogIsland({
  siteId,
  collectionName,
  title,
  locale,
  spec,
  items,
}: CatalogIslandProps) {
  return (
    <FilterableCardGrid
      siteId={siteId}
      collectionName={collectionName}
      title={title}
      locale={locale}
      spec={spec}
      initialItems={items}
    />
  );
}
