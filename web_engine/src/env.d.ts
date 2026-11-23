/// <reference types="astro/client" />

interface ImportMetaEnv {
  readonly PUBLIC_API_BASE_URL?: string;
  readonly BACKEND_API_URL?: string;
  readonly PUBLIC_CDN_BASE_URL?: string;
  readonly PUBLIC_BASE_DOMAIN?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
