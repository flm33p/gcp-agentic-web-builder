# Public Multi-Site Web Engine (`/web_engine`)

Motor de renderizado público multisitio construido con **Astro SSR + React + Tailwind CSS (shadcn/ui)**.

## Responsabilidades
- **Renderizado Dinámico Multisitio y Zero-Bearer SSR**: Sirve sitios web y portfolios por subdominio o ruta consultando al backend privado (`awb-backend`) mediante Identity Tokens OIDC inyectados por los endpoints SSR (`/api/sites/*`) sin exponer secretos al navegador. Media privada servida mediante redirección `302` V4 Signed GET (`/api/sites/{id}/media/{asset_id}`).
- **Sistema de Diseño Híbrido WCAG AA y Multi-idioma**: Soporte monolingüe (**ES** / **EN**) o bilingüe, 8 presets `--awb-*` + estilos personalizados WCAG AA de Firestore, interruptor `show_theme_selector`, importador `DESIGN.md`, y bloques libres HTML/CSS sanitizados con `nh3` + modo Sandbox `iframe`.
- **Islas Interactivas Data Plane**: `FilterableCardGrid` (`CatalogIsland`, carrusel multimedia proxy, paginación y filtro), `SemaphoreEvaluator` (Score Global ponderado + comparador A/B adaptativo), y `RagSynthesisBox` (Markdown enriquecido y modo Documento LaTeX / CV compilado a PDF en cliente vía WASM sin `window.print()`).
- **Exportador Portátil**: Empaquetado completo de cualquier sitio generado en un archivo `.zip` listo para desplegar.
