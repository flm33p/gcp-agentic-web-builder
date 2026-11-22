import type { APIRoute } from "astro";
import { DataPlaneClient } from "../../../lib/api-client.ts";
import { exportSiteToZip } from "../../../lib/zip-exporter.ts";

export const prerender = false;

export const GET: APIRoute = async ({ params }) => {
  const siteId = (params.site_id ?? "").replace(/\.zip$/i, "").trim();
  if (!siteId) {
    return new Response("Missing site_id", { status: 400 });
  }

  const runtimeEnv = (
    globalThis as { process?: { env?: Record<string, string | undefined> } }
  ).process?.env;
  const backendBaseUrl =
    runtimeEnv?.BACKEND_API_URL ||
    runtimeEnv?.PUBLIC_API_BASE_URL ||
    import.meta.env.BACKEND_API_URL ||
    import.meta.env.PUBLIC_API_BASE_URL ||
    "http://localhost:8080";

  const client = new DataPlaneClient({
    baseUrl: backendBaseUrl,
    allowFallback: true,
  });

  const spec = await client.fetchSiteSpec(siteId);
  if (!spec) {
    return new Response(`Site '${siteId}' not found`, { status: 404 });
  }

  const collections: Record<string, Record<string, unknown>[]> = {};
  for (const col of spec.collections) {
    const res = await client.fetchSiteCollection(
      spec.site_id,
      col.collection_name,
      { limit: 100 },
    );
    collections[col.collection_name] = res.items;
  }

  const zipBytes = exportSiteToZip(spec, collections, backendBaseUrl);
  const safeName = siteId.replace(/[^a-zA-Z0-9_-]/g, "") || "site";

  return new Response(zipBytes, {
    status: 200,
    headers: {
      "Content-Type": "application/zip",
      "Content-Disposition": `attachment; filename="${safeName}-astro-site.zip"`,
      "Cache-Control": "no-store",
    },
  });
};
