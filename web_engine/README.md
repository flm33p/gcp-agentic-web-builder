# Public Multi-Site Web Engine (`/web_engine`)

Motor de renderizado público multisitio construido con **Astro + React + Tailwind CSS (shadcn/ui)**.

## Responsabilidades
- **Renderizado Dinámico Multisitio**: Sirve sitios web y portfolios por subdominio o ruta leyendo el `SiteSpec` y colecciones desde **Firestore** y multimedia desde **Cloud Storage** vía Cloudflare CDN.
- **Sistema de Diseño Híbrido y Multi-idioma**: Soporte flexible monolingüe (**ES** / **EN**) o bilingüe, presets y tokens dinámicos (`--awb-*` / `.awb-*` / importador `DESIGN.md`), bloques libres HTML/CSS sanitizados con `nh3` + modo Sandbox `iframe`.
- **Conectividad con el Data Plane**: Conecta islas interactivas (`CatalogIsland`, `SemaphoreEvaluator` con Score Global ponderado, `RagSynthesisBox` con guardrail por tarea) con su `InferenceBinding` correspondiente (`DATABASE_ONLY`, `DECISION_MODEL`, `GENERATIVE_RAG`).
- **Exportador Portátil**: Empaquetado completo de cualquier sitio generado en un archivo `.zip` listo para desplegar.
