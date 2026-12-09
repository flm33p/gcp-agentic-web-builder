# Public Multi-Site Web Engine (`/web_engine`)

Motor de renderizado público multisitio construido con **Astro 5 SSR + React 19 + Tailwind CSS (`shadcn/ui`)**.

---

## Responsabilidades (v4 · ADR-063)

- **Renderizado Dinámico Multisitio y Zero-Bearer SSR**: resuelve cada sitio web por dominio raíz o subdominio (`resolveTenantFromRequest`) contra `GET /api/v1/sites/resolve`, ocultando fallbacks de desarrollo en producción (`NODE_ENV=production`) y mostrando `MaintenanceScreen` (`HTTP 503` con sonda interactiva) cuando procede. Las rutas SSR same-origin (`/api/sites/*`) inyectan Identity Tokens OIDC hacia `awb-backend` cerrado (`awb-web-engine-sa`) y redirigen multimedia privada vía `302` V4 Signed GET.
- **Sistema de Diseño Híbrido WCAG AA, React Bits y Tipografía Autoalojada**:
  - **9 presets WCAG AA** (`minimal`, `terminal`, `bento`, `brutalist`, `obsidian`, `editorial`, `swiss`, `nordic`, `showcase`) + estilos personalizados de Firestore + píldora flotante opcional (`ThemeLocaleToolbar`) y soporte monolingüe/bilingüe (`ES`/`EN`).
  - **18 efectos React Bits** (`useReactBitsEnhancer.ts` + `registry.tsx`) activables con `data-awb-fx`/`data-awb-bg` respetando `prefers-reduced-motion` y previsualización SSR en `/preview/fx`.
  - **12 familias tipográficas `.woff2` (SIL OFL 1.1) autoalojadas** en `src/assets/fonts/` (`fonts.css`, cero peticiones externas a Google Fonts).
  - Bloques libres HTML5/CSS saneados con `nh3` + reglas editoriales *frameless* (`awb-free-blocks.css`) + modo `SandboxIframeBlock` (`allow-same-origin` bloqueado junto a `allow-scripts`).
- **Islas Interactivas Data Plane**:
  - `FilterableCardGrid`: catálogo bilingüe filtrable por categoría, etiquetas y texto, con vistas Grid/Lista, *Quick View*, lightbox de medios (`MediaGalleryIsland`) y acciones cruzadas hacia Evaluador/RAG.
  - `SemaphoreEvaluator`: evaluador System 1 guiado por rúbrica (`component`/`alert`/`verdict`), medidor radial SVG (`RadialScoreGauge`), comparador A/B adaptativo y submódulos web seguros.
  - `RagSynthesisBox`: síntesis Markdown enriquecida por sección aislada (`section_id`) y modo Documento LaTeX / CV con **renderizador `moderncv` PDF 100 % en navegador** (`src/lib/latex-wasm.ts`), descarga `.tex`/`.pdf` y visor *split-pane*.
- **Telemetría Cookieless y Transparencia IA**: beacon ligero `POST /api/sites/[site_id]/events` (pageviews y descargas) y modal discreto de *Privacidad y Aviso Legal* (EU AI Act) mostrado únicamente debajo de funciones especiales con IA.

---

## Verificación Local

```bash
cd web_engine
npm ci
npm run build
npm test
```
