# Public Multi-Site Web Engine (`/web_engine`)

Motor de renderizado público multisitio construido con **Astro + React + Tailwind CSS (shadcn/ui)**.

## Responsabilidades
- **Renderizado Dinámico Multisitio**: Sirve sitios web y portfolios por subdominio o ruta leyendo el `SiteSpec` y colecciones desde **Firestore** y multimedia desde **Cloud Storage** vía Cloudflare CDN.
- **Sistema de Diseño y Multi-idioma**: Soporte nativo **ES / EN**, tokens de diseño dinámicos (*Styles Refero*) y modo Sandbox `iframe` para código HTML/Tailwind libre.
- **Conectividad con el Data Plane**: Conecta widgets interactivos con su `InferenceBinding` correspondiente (`DATABASE_ONLY`, `DECISION_MODEL`, `GENERATIVE_RAG`).
- **Exportador Portátil**: Empaquetado completo de cualquier sitio generado en un archivo `.zip` listo para desplegar.
