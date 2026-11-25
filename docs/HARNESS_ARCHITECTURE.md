# Arquitectura del Harness Agéntico v3 (`HARNESS_ARCHITECTURE.md`)

> [!IMPORTANT]
> Este documento define el diseño arquitectónico completo del **Harness Agéntico v3** para **AI Web & Portfolio Engine** tras el proceso de diseño (`/grill-me`), manteniendo intactas las restricciones innegociables de [`AGENTS.md`](../AGENTS.md): **coste perpetuo \$0/mes** (GCP Free Tier + Cloudflare Free Tier), Python 3.12 (`uv`), Pydantic v2 estricto, Cloud Run ligero sin Chromium/Playwright (< 512 MiB RAM) y separación estricta entre **Plano de Control** y **Plano de Datos**.

---

## 1. Principios de Harness Engineering (Estado del Arte 2025–2026)

La ingeniería de agentes en producción ha consolidado una ecuación fundamental (*OpenAI — Harness Engineering*, *Anthropic — Building Effective Agents*):

$$\text{Agent} = \text{Model} + \text{Harness}$$

El modelo de lenguaje actúa únicamente como la **CPU razonadora**; el **Harness** es el sistema operativo y la memoria que lo rodea: flujo de control determinista, ingeniería de contexto (*Context Engineering*), herramientas tipadas, entornos aislados (*sandboxing*), persistencia externa y bucles de verificación.

### Pilares aplicados al diseño v3

1. **Harness-First Iteration (Corregir infraestructura, no inflar prompts)**:
   Cuando una web generada falla en layout, contrastes, rutas multimedia o invocación de widgets, la solución no es añadir más texto genérico a un único prompt monolítico, sino reforzar el contrato del harness (slots declarativos, proxy same-origin, rutas multimedia renovables y validadores deterministas).
2. **Patrón Orchestrator-Workers (Anthropic)**:
   En lugar de pedirle a un único agente que planifique, extraiga datos de catálogo, diseñe rúbricas System 1 y redacte HTML completo en una sola llamada saturada, el Orquestador descompone `/build` en **Workers especializados** con ventanas de contexto limpias e independientes:
   * *Worker de Catálogo Multimodal & Etiquetado*
   * *Worker de Rúbricas System 1*
   * *Worker de Composición UI Híbrida (HTML/Tailwind + Slots)*
   * *Worker Editorial / Copy Bilingüe & RAG/LaTeX*
3. **Patrón Evaluator-Optimizer con Verificador Determinista**:
   Cada artefacto producido por un Worker pasa por un **Validador Determinista en Python** (0 tokens). Solo si detecta errores concretos (slot faltante, URL inválida, contraste WCAG AA insuficiente o HTML inseguro), ejecuta como máximo **1 bucle acotado de auto-reparación** inyectando el diagnóstico exacto al Worker. Cuando la primera pasada es válida, el coste adicional es **0 tokens**.
4. **Context Engineering & Lazy Skill Slicing**:
   Para evitar el *context rot*, cada Worker carga **bajo demanda** únicamente la **Skill modular** que necesita para su tarea (`modern-ui-web`, `system1-rubric`, `latex-cv`, `catalog-multimodal`), en lugar de arrastrar instrucciones irrelevantes.
5. **Memoria Externalizada y Versionada en Firestore**:
   El estado persistente vive fuera de la ventana de contexto del LLM: **Fuentes Globales** (`ContextSource` con `ETag` + `SHA-256`), `SiteBlueprint`, colecciones dinámicas, **Catálogo Global de Estilos Visuales** y `SiteSpec` inmutable por versión.

---

## 2. Diagnóstico del Sistema Actual (v2) vs. Nuevo Harness v3

> [!TIP]
> Toda la evolución v3 preserva la huella ligera de Cloud Run (256–512 MiB RAM, `min_instance_count = 0`) y evita servicios de pago como Cloud SQL (~10–15 \$/mes) o GCP HTTP(S) Load Balancer + IAP (~18 \$/mes).

| Área | Estado Actual en v2 (Limitaciones Observadas) | Arquitectura Objetivo en Harness v3 (\$0/mes) |
| :--- | :--- | :--- |
| **1. Conectividad del Plano de Datos** | El navegador llama directo a `apiBaseUrl` (`web_engine` -> backend); ante errores de red/CORS cae en `offlinePreviewAction` ("Vista previa offline") o vacía el catálogo al filtrar. | **Proxy Same-Origin en Astro** (`/api/sites/[site_id]/...`) autenticado hacia `awb-backend` mediante **Cloud Run IAM (OIDC)**. Se eliminan por completo `offlinePreviewAction` y los mocks falsos. |
| **2. Frontend Generado y Bloques Especiales** | `SiteExperience.tsx` apila 5 bloques rígidos (`FilterableCardGrid`, `SemaphoreEvaluator`, etc.) y aísla el HTML libre en un `SandboxIframeBlock` desconectado. | **Composición Híbrida por Secciones Libres**: Astro mantiene el esqueleto global (navegación, selector ES/EN independiente y selector de temas opcional) y el LLM maqueta libremente cada sección en HTML/Tailwind guiado por la Skill `modern-ui-web`, inyectando slots oficiales `[data-awb-slot="catalog\|decision\|rag\|media"]` estilizados con las CSS Custom Properties del sitio. |
| **3. Ruido Técnico en Webs Públicas** | Aparecen cabeceras y badges internos (`laptop-comparator · v4 · hybrid_load_balanced`, `Plano de Datos Aislado · $0/mes`, `zero_tokens_badge`, `Bloque HTML aislado en Sandbox iframe seguro`, `Inferencia de RAG · Firestore Vector Search · ...`, proveedor/latencia/tokens). | **Web 100 % orientada al visitante final**: eliminación total de cabeceras técnicas, etiquetas de motor/proveedor/latencia/tokens y avisos de sandbox/zero-tokens en la UI pública (la telemetría queda solo en Monitor Admin y logs). |
| **4. Inferencia de Decisión (System 1)** | `SemaphoreEvaluator` usa un `<textarea>` único con ejemplo de portátil hardcodeado y muestra `question_id` internos (`snake_case`). | **Widget Adaptable + Modo Comparador A/B opcional**: el LLM define en `/build` los campos de entrada del dominio (texto libre y/o selectores/campos numéricos + ejemplos reales), títulos legibles ES/EN por criterio (`noul`/`choice`/`score`) y veredicto visual integrado en la sección. |
| **5. Función RAG y Modo LaTeX -> PDF** | El botón fijo dice *"Generar Síntesis / CV Adaptado"* incluso en webs no curriculares, y *"Imprimir / Guardar PDF"* ejecuta `window.print()` imprimiendo toda la página web. | **Dualidad limpia con Tick exclusivo**: sin el tick, asistente RAG genérico en Markdown rico con CTA contextual al propósito del sitio y **sin botón Imprimir**. Con el tick **"Modo Documento LaTeX / CV"**, el LLM genera código LaTeX estándar en un editor editable en la web con **"Descargar `.tex`"** y **"Generar PDF"** compilado en cliente vía **WebAssembly bajo demanda (BusyTeX / SwiftLaTeX, 0 RAM en Cloud Run)** + fallback ligero PDF en navegador. |
| **6. Catálogo Multimedia y Lote IA por Campo** | Imágenes rotas (`403` por `public_access_prevention = "enforced"` o Signed URLs caducadas a los 15 min) y sin editor individual ni generación por campo. | **Endpoint público de media con Signed GET V4 renovable** (`GET /api/v1/sites/{site_id}/media/{asset_id}` -> `302` con caché CDN) + **Editor individual de fichas** en `Revisar Planes` y en vivo en `Mis Sitios Web` (todos los campos opcionales exigiendo `>= 1` campo relleno) + **Toggles IA en lote por columna** (multimodal en imagen/vídeo + System 1 para etiquetas cerradas). |
| **7. Fuentes Sincronizables Globales** | `reference_sources` aisladas en el Evaluador; `sync_site` solo refresca `rag_chunks` y colecciones `projects`/`news` sin actualizar el sitio. | **Panel único de Fuentes Globales del Sitio** (en `Crear Proyecto`, `Revisar Planes` y `Mis Sitios Web`) que alimenta HTML, RAG, Catálogo y Evaluador. El Sync `ETag` + `SHA-256` ejecuta **actualización inteligente en cascada** (vectores RAG delta + ítems nuevos respetando ediciones manuales + refresco dinámico del `SiteSpec`; 0 tokens si no hay cambios). |
| **8. Seguridad Cloud Run IAM y Topología** | `MCP_ADMIN_TOKEN` estático, `allUsers` en `awb-backend` y topología `cloudflare_edge` redundante frente a `hybrid_load_balanced`. | **Zero-Bearer / Cloud Run IAM real (\$0/mes)**: retirada de `MCP_ADMIN_TOKEN` y `cloudflare_edge`; `awb-backend` cierra `allUsers` (solo `roles/run.invoker`). En `studio.` login con **Google Identity Services** + proxy OIDC same-origin; en MCP auth IAM nativa con solo **`plan_site`** y **`create_site`** (creación aditiva, sin edición de planes). |
| **9. Estilos Personalizados y UX Admin** | `StyleTheme` cerrado a 4 valores, barra pública siempre visible, contraste pobre en botones `ES`/`EN` activos y textareas LLM pequeños. | **Catálogo global de Estilos en Firestore** (4 presets + N estilos personalizados con nombre propio, manuales o generados por IA con validación WCAG AA), **switch por web** para ocultar el selector de temas (`show_theme_selector`, independiente de `ES`/`EN`) y áreas de texto LLM amplias/expandibles. |

---

## 3. Diagramas de Arquitectura del Harness v3

### 3.1 Diagrama 1: Las 6 Capas del Harness v3 (Orchestrator-Workers + Verification Loop)

```mermaid
flowchart TD
    subgraph L1["Capa 1: Orquestador de Ciclo de Vida (Control Plane)"]
        PlanReq["Entrada /plan o /build\n(SiteBlueprint + Fuentes Globales + Catálogo)"]
        Orch["Orquestador Determinista\nPlannerService / SiteService"]
        PlanReq --> Orch
    end

    subgraph L2["Capa 2: Context Slicing & Skills bajo Demanda"]
        S1["Skill: modern-ui-web\n(HTML/Tailwind + Tokens + WCAG + Slots)"]
        S2["Skill: system1-rubric\n(Campos entrada + Criterios noul/choice/score)"]
        S3["Skill: latex-cv\n(Plantilla LaTeX segura sin shell-escape)"]
        S4["Skill: catalog-multimodal\n(Extracción en lote por campo vacío)"]
    end

    subgraph L3["Capa 3: Pool de Workers Especializados"]
        W_Cat["Worker Catálogo\n(Multimodal + Decision Model)"]
        W_Dec["Worker Evaluador\n(Rúbricas + Esquema Inputs)"]
        W_UI["Worker UI Híbrida\n(Secciones HTML/Tailwind + Slots)"]
        W_Copy["Worker Editorial & RAG\n(i18n ES/EN + Prompts RAG/LaTeX)"]
    end

    subgraph L4["Capa 4: Contrato Híbrido & Verificador Determinista"]
        Verify["Validador Determinista (0 Tokens)\n1. Slots [data-awb-slot] únicos\n2. URLs media válidas (/media/id)\n3. Contraste WCAG AA (>=4.5:1)\n4. Saneo HTML / LaTeX / Sin badges internos"]
        Repair["Bucle Auto-Reparación\n(Máx. 1 reintento con errores exactos)"]
    end

    subgraph L5["Capa 5: Memoria Persistente & CDN"]
        FS[("Firestore\nBlueprints, SiteSpec, Estilos,\nColecciones y Vectores RAG")]
        GCS[("Cloud Storage + Signed GET V4\nMultimedia privada renovable")]
    end

    Orch --> S1 & S2 & S3 & S4
    S4 --> W_Cat
    S2 --> W_Dec
    S1 --> W_UI
    S3 --> W_Copy

    W_Cat & W_Dec & W_UI & W_Copy --> Verify
    Verify -->|"Fallo detectado (intento 1)"| Repair
    Repair -->|"Re-evalúa Worker afectado"| Verify
    Verify -->|"Aprobado"| FS
    Verify -->|"Referencias media resueltas"| GCS
```

### 3.2 Diagrama 2: Secuencia `/plan`, Edición de Catálogo/Estilos y `/build` Verificado

```mermaid
sequenceDiagram
    autonumber
    participant Admin as "Admin Flutter (studio.)"
    participant Proxy as "Proxy OIDC (admin_panel)"
    participant Orch as "Orquestador Backend (Cloud Run)"
    participant Skills as "Context Slicer (Skills)"
    participant LLM as "Motor Creación / Multimodal"
    participant Check as "Validador Determinista"
    participant DB as "Firestore + GCS"

    Admin->>Proxy: 1. Solicita /plan con Fuentes Globales + Goal
    Proxy->>Orch: 2. Reenvía con ID Token Google + Cloud Run OIDC
    Orch->>LLM: 3. Propone SiteBlueprint (Secciones, Colecciones, Evaluador)
    LLM-->>Orch: 4. JSON estructurado
    Orch-->>Admin: 5. SiteBlueprint editable en Revisar Planes

    Note over Admin,DB: Edición opcional: Fichas individuales, Toggles IA por campo y Estilos personalizados
    Admin->>Orch: 6. Ejecuta generación IA en lote solo en columnas marcadas
    Orch->>Skills: 7. Carga Skill catalog-multimodal (+ Decision Model para tags)
    Skills->>LLM: 8. Rellena únicamente campos vacíos seleccionados
    LLM-->>DB: 9. Persiste fichas actualizadas en Firestore

    Admin->>Orch: 10. Pulsa "Aprobar Plan y Publicar Web" (/build)
    Orch->>Skills: 11. Invoca Workers paralelos (UI Híbrida, Evaluador, i18n/LaTeX)
    Skills->>LLM: 12. Genera HTML/Tailwind por sección + slots [data-awb-slot]
    LLM-->>Check: 13. Salida candidata
    alt Falla regla (slot faltante, contraste WCAG o HTML inseguro)
        Check-->>LLM: 14. 1x Auto-Reparación con lista exacta de fallos
        LLM-->>Check: 15. Salida corregida
    end
    Check->>DB: 16. Guarda SiteSpec verificado e indexa RAG delta
    Orch-->>Admin: 17. Web publicada sin mocks ni ruido técnico
```

### 3.3 Diagrama 3: Renderizado Híbrido en `web_engine` y Proxy Same-Origin

```mermaid
flowchart LR
    Visitor["Visitante / Navegador"] -->|"HTTPS *.dominio o /sites/id"| AstroSSR["Astro SSR Shell (web_engine)\n• Header limpio + Nav opcional\n• Selector ES/EN independiente\n• Selector de Temas (solo si show_theme_selector=true)"]

    AstroSSR -->|"Inyecta CSS Tokens WCAG AA"| Sections["Secciones Híbridas HTML/Tailwind\n(Generadas y saneadas por el LLM)"]
    Sections -->|"[data-awb-slot='catalog']"| IslandCat["Isla React: Catálogo Filtrable\n(Fotos, Vídeos, Tags, Búsqueda)"]
    Sections -->|"[data-awb-slot='decision']"| IslandDec["Isla React: Evaluador Adaptable\n(Inputs del dominio + Modo A/B)"]
    Sections -->|"[data-awb-slot='rag']"| IslandRag["Isla React: Asistente RAG\n(Markdown o Tick LaTeX -> WASM PDF)"]
    Sections -->|"[data-awb-slot='media']"| IslandMed["Isla React: Galería Multimedia"]

    IslandCat & IslandDec & IslandRag -->|"Fetch same-origin /api/sites/..."| WebProxy["API Routes Astro (Same-Origin)"]
    WebProxy -->|"Metadata Server OIDC ID Token\n(roles/run.invoker)"| Backend["awb-backend Privado (Cloud Run IAM)"]
    IslandCat & IslandMed -->|"GET /api/sites/{id}/media/{asset_id}"| WebProxy
    WebProxy -->|"Redirect 302 a Signed GET V4 renovable"| GCS["GCS Bucket Privado + CDN"]
```

### 3.4 Diagrama 4: Autenticación Zero-Bearer con Cloud Run IAM (\$0/mes)

```mermaid
sequenceDiagram
    autonumber
    participant User as "Administrador (Navegador)"
    participant GIS as "Google Identity Services"
    participant AdminSPA as "studio. (Nginx + Proxy OIDC)"
    participant WebSSR as "web_engine (Cloud Run SA)"
    participant Sched as "Cloud Scheduler (SA)"
    participant MCP as "Cliente MCP (Claude/Cursor)"
    participant Back as "awb-backend (IAM Privado, sin allUsers)"

    rect rgb(235, 245, 255)
    Note over User,Back: Canal 1: Panel Admin (studio.) — Sin MCP_ADMIN_TOKEN ni Load Balancer IAP ($0/mes)
    User->>GIS: Inicia sesión con botón "Google Sign-In"
    GIS-->>User: Devuelve Google ID Token (email verificado)
    User->>AdminSPA: Petición same-origin (/api/admin/...) con Google ID Token
    AdminSPA->>AdminSPA: Valida email autorizado + firma RS256 + adjunta OIDC IAM del Metadata Server
    AdminSPA->>Back: Invoca Cloud Run IAM (roles/run.invoker)
    Back-->>AdminSPA: Respuesta JSON Control Plane
    end

    rect rgb(240, 255, 240)
    Note over WebSSR,Back: Canal 2 y 3: Tráfico Público (web_engine) y Cron (Cloud Scheduler)
    WebSSR->>Back: Llama con OIDC ID Token de web-engine-sa (audience = backend URL)
    Sched->>Back: POST /api/v1/admin/sites/{id}/sync con OIDC de scheduler-sa
    end

    rect rgb(255, 245, 235)
    Note over MCP,Back: Canal 4: Agente MCP Externo — Solo tools aditivas (plan_site, create_site)
    MCP->>Back: POST /mcp/sse con gcloud identity-token o gcloud run services proxy
    Back-->>MCP: Ejecuta plan_site / create_site + Auditoría en Telegram
    end
```

### 3.5 Diagrama 5: Sincronización Global en Cascada (`ETag` + `SHA-256`)

```mermaid
sequenceDiagram
    autonumber
    participant Trigger as "Cron Diario / Botón Sync"
    participant Sync as "SyncService (Cascada)"
    participant Ext as "GitHub API / markdown.new / PDFs"
    participant FS as "Firestore (Estado + Vectores)"
    participant LLM as "Workers IA (Solo en Delta)"

    Trigger->>Sync: Comprueba Fuentes Globales del Sitio
    Sync->>Ext: HEAD / GET condicional (If-None-Match: ETag)
    alt HTTP 304 Not Modified o todos los SHA-256 coinciden
        Sync-->>Trigger: 0 cambios -> 0 tokens IA, 0 escrituras en Firestore
    else Existen fuentes o chunks modificados
        Sync->>LLM: 1. Re-calcula embeddings SOLO de chunks modificados (RAG Delta)
        Sync->>LLM: 2. Extrae nuevos ítems de Catálogo respetando fichas editadas manualmente
        Sync->>LLM: 3. Actualiza bloques/resúmenes dinámicos del SiteSpec afectados
        Sync->>FS: Guarda rag_chunks, colección y nueva revisión de SiteSpec
        Sync-->>Trigger: Notifica resumen de cambios en Telegram
    end
```

---

## 4. Especificación de las 4 Skills del Harness y del Validador Determinista

### 4.1 Skills Modulares Bajo Demanda

| Skill ID | Cuándo se inyecta | Directrices clave que aporta al Worker |
| :--- | :--- | :--- |
| **`modern-ui-web`** | Worker de Composición UI en `/build` (secciones híbridas HTML/Tailwind) | Semántica HTML5 accesible, layouts responsivos modernos (Grid/Bento/Editorial/Asymmetric), jerarquía tipográfica clara, uso obligatorio de variables `--refero-*`, contraste WCAG AA (`>= 4.5:1`), cero badges técnicos internos y sintaxis exacta de inserción de slots `<div data-awb-slot="..."></div>`. |
| **`system1-rubric`** | Worker de Evaluador en `/plan` y `/build` cuando existe `DECISION_EVALUATOR` | Diseño de campos de entrada adaptados al dominio (`input_schema`: texto libre, selects, rangos numéricos y ejemplos reales en ES/EN), soporte para modo comparador A/B (`supports_comparison`), y rúbricas `noul`/`choice`/`score` con títulos humanos localizados (nunca exponer IDs `snake_case`). |
| **`latex-cv`** | Worker RAG cuando `latex_pdf_mode = true` en el bloque RAG | Instrucciones de sistema orientadas a generar **código LaTeX estándar autocontenido** (`article` / `moderncv`-like con paquetes básicos soportados por WASM: `geometry`, `enumitem`, `hyperref`, `titlesec`), escape estricto de caracteres (`%`, `&`, `_`, `$`, `#`) y prohibición de primitivas peligrosas (`\write18`, `\openout`, `\input{/etc/...}`). |
| **`catalog-multimodal`** | Generación IA en lote por columna en `Revisar Planes` y `Mis Sitios Web` | Análisis de imágenes/vídeos vía URL temporal o bytes inline + metadatos existentes de cada ficha para rellenar **únicamente** las columnas vacías activadas por el usuario; para columnas de etiquetas cerradas delega la clasificación en el **Decision Model (System 1)** cuando está disponible. |

### 4.2 Reglas del Validador Determinista (Pre-Publicación en `/build`)

Antes de persistir cualquier `SiteSpec` en Firestore, el Harness ejecuta **6 comprobaciones deterministas** (coste 0 tokens; máximo 1 bucle de auto-reparación si alguna falla):

1. **Integridad de Slots**: Cada componente interactivo activo (`catalog_db`, `decision_evaluator`, `rag_assistant`, `media_gallery`) tiene exactamente un contenedor `[data-awb-slot="<widget_id>"]` válido en la sección HTML correspondiente.
2. **Resolución de Multimedia**: Toda imagen o vídeo referenciado en el HTML de sección o en fichas de catálogo apunta a un `asset_id` existente (`/api/sites/{site_id}/media/{asset_id}`) o URL pública verificada, prohibiendo enlaces inventados o URLs crudas de buckets privados.
3. **Contraste Visual WCAG AA**: Validación matemática de luminancia relativa entre colores de fondo, superficie, texto, acento y estados activos (`active_text` vs `active_bg` >= `4.5:1`), corrigiendo errores de legibilidad como botones oscuros sobre fondo oscuro en el selector `ES`/`EN` o tarjetas de tema personalizado.
4. **Sanitización Estructural HTML**: Eliminación/rechazo de `<script src=...>`, `<iframe>` incrustados no autorizados, `<object>`, `<embed>`, `<base>`, `<meta http-equiv>`, `javascript:` y accesos DOM (`document.cookie`, `window.top`, `window.parent`).
5. **Ausencia de Ruido Técnico Interno**: Comprobación de que el copy/HTML generado no incluya cadenas de diagnóstico internas (`zero_tokens_badge`, `0 Tokens`, `Sandbox iframe`, `Plano de Datos Aislado`, nombres de modelos internos o hashes).
6. **Validación de Esquema Pydantic v2 y Seguridad LaTeX**: Validación estricta (`extra="forbid"`) de `SiteSpec`, `EvaluatorInputSchema` y estilos; y si el bloque RAG tiene `latex_pdf_mode=true`, verificación de estructura `\documentclass` ... `\begin{document}` ... `\end{document}` libre de primitivas de ejecución de sistema.

---

## 5. Plan de Ejecución por Lotes (v3)

La implementación de esta arquitectura se divide en **5 Lotes incrementales y verificables** antes de pasar al Dogfooding final de los 4 sitios reales:

1. **Lote 1 — Cloud Run IAM (\$0/mes), Retirada de `MCP_ADMIN_TOKEN` / `cloudflare_edge`, Contratos OpenAPI v3 y Tools MCP Aditivas**:
   * Eliminar `MCP_ADMIN_TOKEN` de `backend`, `.env.example`, `infra` (Secret Manager) y `admin_panel`, cerrando `awb-backend` con Cloud Run IAM real (quitar `allUsers`).
   * Añadir proxy OIDC same-origin en `admin_panel` (verificación Google ID Token para `studio.`) y en `web_engine`.
   * Eliminar `DeploymentTarget.CLOUDFLARE_EDGE` dejando `gcp_primary` y `hybrid_load_balanced`.
   * Actualizar contratos Pydantic v2, `openapi.json` y `openapi_models.dart` para: secciones híbridas (`html_template_es/en`, `slot_ids`), `EvaluatorInputSchema` + modo A/B, `rag_mode` + `latex_pdf_mode`, `CatalogItem` flexible (`>= 1` campo), catálogo global de estilos (`CustomStyleTheme`), `show_theme_selector` y fuentes globales unificadas.
   * Exponer en `FastMCP` las nuevas tools aditivas **`plan_site`** y **`create_site`** (manteniendo auditoría en Telegram y sin tool de edición de planes por seguridad).

2. **Lote 2 — Motor Harness v3 de 6 Capas, 4 Skills Modulares, Catálogo IA en Lote + Signed GET Media y Sync en Cascada**:
   * Implementar el módulo de Skills (`modern-ui-web`, `system1-rubric`, `latex-cv`, `catalog-multimodal`) y el **Validador Determinista** con 1 reintento de auto-reparación.
   * Implementar `GET /api/v1/sites/{site_id}/media/{asset_id}` (Signed GET V4 renovable + `Cache-Control` CDN) y `GET/POST/PUT/DELETE` para fichas individuales de catálogo y generación IA en lote por columna.
   * Implementar CRUD de estilos personalizados con validación WCAG AA (`GET/POST/DELETE /api/v1/admin/styles`, generación asistida por IA).
   * Unificar `ContextSource` a nivel global del sitio y actualizar `SyncService.sync_site` con propagación en cascada (RAG delta + catálogo respetando ediciones manuales + refresco dinámico de `SiteSpec`).

3. **Lote 3 — Motor Web Híbrido (`web_engine`): Secciones HTML/Tailwind, Proxy Same-Origin, Decisión A/B y RAG LaTeX->PDF WASM**:
   * Sustituir llamadas directas del navegador y `offlinePreviewAction` por **API Routes same-origin en Astro** (`/api/sites/...` con OIDC IAM en servidor).
   * Renderizar secciones híbridas HTML/Tailwind del LLM montando las islas React (`FilterableCardGrid`, `SemaphoreEvaluator`, `RagSynthesisBox`, `MediaGalleryIsland`) en los slots `[data-awb-slot]` sin cabeceras técnicas ni badges internos.
   * Añadir soporte de estilos dinámicos + `show_theme_selector` + contraste corregido en selector `ES`/`EN`.
   * Renovar `SemaphoreEvaluator` (campos adaptables del dominio + comparador A/B + etiquetas legibles) y `RagSynthesisBox` (Markdown rico sin `window.print()` ni texto fijo de CV, y editor `.tex` + compilación WASM en navegador bajo demanda cuando `latex_pdf_mode=true`).
   * Mejorar `FilterableCardGrid` para mostrar imágenes/vídeos mediante `/api/sites/{id}/media/{asset_id}`, filtros estables sin vaciado ante errores y renderizado limpio de campos opcionales.

4. **Lote 4 — Panel Admin Flutter Web v3 (`studio.` / `builder.`)**:
   * Sustituir el login por Bearer Token en `studio.` por **"Iniciar sesión con Google"** (*Google Identity Services*) manteniendo el modo Demo aislado en `builder.`.
   * Retirar `cloudflare_edge` del wizard/designer y ampliar todas las cajas de texto de instrucciones para el LLM (multilínea amplia / expandible).
   * Construir el **Editor Individual de Catálogo + Generación IA en Lote por Columna** (subida directa de foto/vídeo, tags y campos opcionales con regla `>= 1` relleno) tanto en `Revisar Planes` como en vivo desde `Mis Sitios Web`.
   * Unificar el **Panel de Fuentes Globales** (eliminando adjuntos locales por sección), añadir el selector de estilos personalizados (`+ Nuevo Estilo` manual o con IA) y el switch **"Mostrar selector de temas en la web pública"**, así como el tick **"Modo Documento LaTeX / CV"** en bloques RAG.

5. **Lote 5 — Verificación Integral E2E, DevSecOps y Cierre Documental**:
   * Actualizar y ampliar suites `pytest`, tests de `web_engine` (`node --test`), `flutter test` / `flutter analyze` / `flutter build web`, y validaciones `ruff`, `bandit`, `terraform validate` y `Gitleaks`.
   * Verificar que ningún secreto/token estático permanezca en el flujo de autenticación y actualizar [`PROGRESS.md`](PROGRESS.md).
