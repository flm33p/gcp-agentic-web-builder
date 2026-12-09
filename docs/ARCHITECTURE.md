# Arquitectura del Sistema (Referencia Vigente v4 · ADR-063)

> [!NOTE]
> Este documento es la **fuente de verdad técnica vigente** de **AI Web & Portfolio Engine** tras la evolución v3/v4 (hasta **ADR-063+**). Los documentos fundacionales [`archive/PRD_MASTER.md`](archive/PRD_MASTER.md) y [`archive/HARNESS_ARCHITECTURE.md`](archive/HARNESS_ARCHITECTURE.md) conservan el diseño histórico inicial y las decisiones de origen.

---

## 1. Visión General Multi-Cloud (`$0.00/mes`)

La plataforma separa de forma física y lógica el **Panel de Control privado** (`studio.flm33p.com`), un **Panel Demo aislado en VPC sin secretos** (`builder.flm33p.com`) y el **Motor Web Público multi-tenant** (`flm33p.com` y `*.flm33p.com`), operando íntegramente sobre las capas gratuitas perpetuas de **Google Cloud Platform** y **Cloudflare**.

![Arquitectura Multi-Cloud $0/mes](diagrams/es/01-system-overview-cloud.svg)

> Notas técnicas del diagrama: [`DIAGRAMS_GUIDE.md §1`](diagrams/DIAGRAMS_GUIDE.md#1-arquitectura-cloud-global)

### Topología de Servicios y Enrutamiento Edge
1. **Cloudflare Edge (`infra/modules/cloudflare_edge/`)**:
   - **DNS Wildcard + Apex**: registros CNAME proxied `@`, `www`, `studio`, `builder` y `*` (wildcard dinámico para subdominios sin re-aplicar Terraform por cada sitio nuevo).
   - **Worker Load Balancer (`hybrid_lb.js`)**: enruta `studio.` → `awb-admin-panel`, `builder.` → `awb-demo-panel`, y el tráfico público → `awb-web-engine` preservando `X-Forwarded-Host` e inyectando el secreto compartido `X-AWB-Origin-Verify`.
   - **Caché de Borde + Resiliencia `stale-if-error`**: usa `caches.default` para `GET`/`HEAD` públicos (normalizando idioma `es`/`en` en la clave y excluyendo `studio.`, `builder.`, `/ai-action`, `/events` y `503` mantenimiento) y conserva una copia de respaldo `__awb_stale=1` (24 h) servida con `X-AWB-Edge-Cache: STALE` si el origen falla o agota el timeout.
   - **Cloudflare Zero Trust Access**: protege `studio.flm33p.com` antes de alcanzar Cloud Run, emitiendo `Cf-Access-Jwt-Assertion` validado en el proxy.
2. **GCP Cloud Run v2 (`infra/modules/gcp_cloud_run/`)**:
   - Cuatro servicios ligeros (`min_instance_count = 0`, `cpu_idle = true`, `concurrency = 80`):
     - `awb-backend` (`512 MiB`, `timeout = 1800s`, **sin `allUsers`** — accesible solo con `roles/run.invoker`).
     - `awb-web-engine` (Astro 5 SSR + Islas React 19, `max_instance_count = 3`, probe `tcp_socket` + `liveness_probe` `/healthz`).
     - `awb-admin-panel` (SPA Flutter Web servida por Nginx tras proxy Node 22 same-origin en `admin_panel/proxy/server.mjs`).
     - `awb-demo-panel` (misma imagen Docker en modo `demo_isolated` detectado en runtime vía `GET /auth/config`, conectada por **Direct VPC Egress** a `demo-isolated-vpc` con denegación total de egress y 0 secretos).

---

## 2. Separación Control Plane vs. Data Plane e Inferencia Dual

El principio arquitectónico central del sistema es que **las cuotas, credenciales e historial de creación del administrador jamás comparten superficie ni presupuesto con los visitantes públicos**.

![Dual Inference y Aislamiento de Planos](diagrams/es/02-control-vs-data-plane-inference.svg)

> Notas técnicas del diagrama: [`DIAGRAMS_GUIDE.md §2`](diagrams/DIAGRAMS_GUIDE.md#2-inferencia-dual-y-aislamiento-de-planos)

### Los 4 Motores del Plano de Datos (`Data Plane`)
Cada sección especial generada en un `SiteSpec` se vincula a uno de cuatro motores de ejecución gobernados por `InferenceBinding` y encapsulados tras rutas SSR same-origin en Astro (`web_engine/src/pages/api/sites/[site_id]/*`):

1. **`DATABASE_ONLY` — Catálogo Estructurado (0 tokens en visita)**:
   - Consultas directas sobre colecciones en Firestore (`sites/{site_id}/collections/{col}/items/{id}`) filtrables por **categoría**, **etiquetas**, búsqueda textual y traducción bilingüe (`CatalogItem.translations`).
   - La galería multimedia se sirve mediante redirección `302` a URLs firmadas V4 de GCS cacheadas 45 minutos en memoria (`MediaService`, `GET /api/v1/sites/{site_id}/media/{asset_id}`).
2. **`DECISION_MODEL` — Inferencia Rápida "System 1" (`DecisionGateway`)**:
   - Conectores soportados: **Gemini Decisions API (`gemini-decision-1` vía `google-genai` `v1beta`)**, **Cloudflare Workers AI (`@cf/cloudflare/clef-flash`)**, **Ollama nativo (`POST /v1/systemone` para `clef-flash`/`nimble`/`tev1`)**, **Jev API** y fallback determinista calibrado.
   - Evalúa en paralelo preguntas tipadas **`noul`** (booleana), **`choice`** (selección cerrada) y **`score`** (rúbrica ordenada) estructuradas por rol (`component` puntuable, `alert` de riesgo con peso `0.0` y `verdict` final) en ~50–200 ms con **0 tokens de salida facturados**.
   - `SemaphoreEvaluator.tsx` presenta veredicto hero radial, alertas activas, rejilla de componentes y modo comparador A/B adaptativo.
3. **`GENERATIVE_RAG` — Pool Multi-Modelo "System 2" + Búsqueda Vectorial Aislada (`DualInferenceGateway`)**:
   - Permite configurar hasta **3 conexiones nombradas en pool** (`web_connection_ids`) con balanceo **round-robin**, *circuit breaker* con failover automático entre nodos del pool y clave de caché compartida `SHA-256`.
   - Búsqueda vectorial estricta en Firestore (`:runQuery findNearest`, 768 dimensiones con `gemini-embedding-001`) filtrada por índice compuesto **`(site_id, section_id, embedding)`** para impedir fugas de contexto entre secciones.
   - Rate limiting de doble capa: límite global de Data Plane (`120 req/min` por defecto) + límite configurable por sitio (`visitor_rate_limit_per_min`), junto a caché LRU/TTL acotada (`512` entradas, `600 s`).
4. **Compilación Documental `LaTeX → PDF` 100 % en Navegador (`web_engine/src/lib/latex-wasm.ts`)**:
   - En modo `latex_document`, el LLM rellena únicamente el cuerpo conservando determinísticamente el preámbulo de la plantilla base configurable (`latex_template`, ej. `\documentclass{moderncv}`).
   - El navegador renderiza el PDF localmente (parser de llaves balanceadas, estilos `classic`/`casual`/`banking`, 5 fuentes Type1 y descarga `.tex`/`.pdf`), evitando **Cloud Run con TeXLive o Chromium (>2 GiB RAM)** y evitando `window.print()`.

### Submódulos Web Seguros y Telemetría Cookieless
* **`SafeWebContextService` (`backend/app/services/web_context_service.py`)**: permite al Evaluador y al RAG consultar URLs (`markdown.new` con filtro anti-SSRF estricto: solo HTTPS público, bloqueo de IPs privadas/loopback/CGNAT/metadatos y límite `256 KB`) o búsqueda web en vivo, verificados con System 1 `noul` y saneados con `scrub_output`.
* **Telemetría sin cookies (`TelemetryService`)**: `POST /api/sites/{site_id}/events` registra pageviews (suprimiendo bots), descargas y acciones IA en `_telemetry_events` / `_telemetry_daily` (TTL 30 días) anonimizando la IP mediante hash `HMAC-SHA256` rotatorio diario.

---

## 3. Harness Agéntico Nativo v3/v4 (`HarnessService`)

En lugar de delegar la generación web a frameworks pesados o prompts monolíticos propensos a *context rot*, el backend implementa un **harness determinista en Python** (`backend/app/services/harness_service.py`) ejecutable por streaming **SSE (`text/event-stream`)** con límite Cloud Run de **1800 s**, *heartbeats* cada 15 s y métricas en vivo (`waiting`/`thinking`/`generating`, `tok/s`).

![Pipeline SSE del Harness Agéntico v3/v4](diagrams/es/03-agentic-harness-v4-pipeline.svg)

> Notas técnicas del diagrama: [`DIAGRAMS_GUIDE.md §3`](diagrams/DIAGRAMS_GUIDE.md#3-pipeline-del-harness-agéntico)

### Flujo de 7 Pasos Acotados y Relevo `HANDOFF`
1. **Paso 1 — Borrador e Hidratación**: guarda el `SiteBlueprint` como borrador en Firestore antes de consumir tokens, hidrata la bóveda `AES-256-GCM` y resuelve conexiones nombradas.
2. **Paso 2 — Análisis de Fuentes y Contexto**: ingesta repositorios GitHub (`If-None-Match`/`ETag`), URLs vía `markdown.new`, archivos `.txt`/`.md`/`.csv`/`.json` y **PDFs privados en GCS** mediante descarga autenticada OAuth2 + `pypdf` (`IngestionService` + `MediaService.download_object_async`). Las imágenes de referencia visual se procesan como adjuntos efímeros en RAM sin persistirse.
3. **Paso 3 — Diseño 1-Shot Delimitado + Traducción**: genera la página completa en **1 sola llamada LLM** en `default_locale` usando delimitadores HTML/CSS (`<!-- AWB_META -->`, `<!-- AWB_BLOCK -->`, `<!-- AWB_SLOT -->`, `<!-- AWB_SANDBOX -->`, procesados por `block_markup_parser.py`). Si hay idioma secundario, **Google Cloud Translation API v3** (`translation_service.py`, 500k caracteres/mes gratis) traduce texto preservando `<svg>`/`<style>`/`<code>` (con fallback a LLM en local).
4. **Paso 4 — Catálogos e i18n**: siembra o enriquece fichas por lotes (`CatalogService` / `allow_new_items`) y traduce campos configurables (`category`, `summary`, `description`, etc.).
5. **Paso 5 — Síntesis de Rúbricas System 1**: genera el esquema de entrada adaptativo y las preguntas calibradas `component`/`alert`/`verdict`.
6. **Paso 6 — Indexación RAG por Lotes**: fragmenta e indexa vectores (`<=50` elementos y `<=40.000` chars por petición de embedding) bajo `(site_id, section_id)` respetando el límite de tamaño por `:commit` en Firestore.
7. **Paso 7 — Publicación Atómica y Snapshot**: persiste `SiteSpec`, colecciones y hasta **10 versiones históricas** para rollback en 1 clic a 0 tokens. Si ocurre cualquier fallo, el último `SiteSpec` publicado permanece intacto y se envía alerta a Telegram.

* **Relevo `HANDOFF`**: si un tramo supera `harness_stream_slice_max_seconds` con presupuesto restante, el backend guarda checkpoint y emite `HarnessEventKind.HANDOFF`; el cliente Flutter reanuda automáticamente desde el paso $N$.
* **Context Slicing + Verificador a 0 Tokens + Reparación Acotada**: `SkillRegistry` (`harness_skills.py`) carga bajo demanda solo la skill necesaria (`modern-ui-web`, `system1-rubric`, `latex-cv`, `catalog-multimodal`); `html_sanitizer.py` (`nh3` en Rust) elimina scripts y handlers; `harness_validator.py` comprueba contraste WCAG AA (`>=4.5:1`), anclas internas y unicidad de `[data-awb-slot]`, disparando **como máximo 1 bucle de reparación** únicamente sobre los bloques defectuosos.
* **Iteración Quirúrgica (`POST /api/v1/admin/sites/{site_id}/iterate`) y Vía 0-Tokens (`apply-config`)**: después de publicar, los cambios estructurales puntuales parchean solo los bloques afectados mediante `<!-- AWB_PATCH op="update|insert|delete" -->`, mientras los cambios de paleta, conexiones, plantillas `.tex`, límites o dominio se aplican a **0 tokens LLM**.

### Sistema de Diseño Modular (`--awb-*` y React Bits)
* **9 temas WCAG AA integrados**: `minimal`, `terminal`, `bento`, `brutalist`, `obsidian`, `editorial`, `swiss`, `nordic`, `showcase` + creador `+ Nuevo Estilo` con importador `DESIGN.md` (`0` tokens) y auto-ajuste de contraste.
* **18 efectos React Bits curados** (`visual_effects_catalog.py`) activables declarativamente vía `data-awb-fx` / `data-awb-bg` (admitidos por `nh3`), con previsualización SSR en `/preview/fx` y respeto estricto a `prefers-reduced-motion`.
* **12 familias tipográficas SIL OFL `.woff2` autoalojadas** en `web_engine/src/assets/fonts/` (0 peticiones a `fonts.googleapis.com`).

---

## 4. Sincronización Serverless (`ETag` + `SHA-256`) y FastMCP

* **Dispatcher Único Horario (`Cloud Scheduler` cada 6h → `POST /api/v1/admin/sync/dispatch`)**:
  1. Comprueba cabeceras `If-None-Match` (`ETag`) / `Last-Modified` (`HTTP 304 Not Modified` = 0 tokens, 0 escrituras).
  2. Si cambió, limpia ruido dinámico y compara `SHA-256` por `chunk_id`.
  3. Recalcula embeddings solo para fragmentos alterados y aplica **parcheo quirúrgico** únicamente sobre bloques `free_html` etiquetados con `source_section_id`, respetando `max_patches_per_day` y haciendo rollback seguro si el HTML resultante es inválido.
* **Servidor FastMCP (`/mcp/sse`, `backend/app/mcp/server.py`)**:
  - Expone **7 herramientas** reutilizando los mismos servicios internos que la API REST: `list_sites_status`, `get_site_blueprint`, `query_site_rag` (con `section_id`), `get_run_trace`, `trigger_site_sync`, `plan_site` y `create_site`.
  - Protegido con protección contra DNS Rebinding (`TransportSecuritySettings`) y autenticación OIDC dedicada mediante `awb-mcp-client-sa` (ver [`SECURITY_AND_THREAT_MODEL.md`](SECURITY_AND_THREAT_MODEL.md)), accesible en local vía el puente Stdio [`scripts/mcp_cloud_run_bridge.py`](../scripts/mcp_cloud_run_bridge.py).

---

## 5. Pipeline Único de Contratos (`OpenAPI 3.1 → Dart & TypeScript`)

Para eliminar por completo la deriva entre Python, Flutter Web y Astro/React:
1. Los esquemas **Pydantic v2** (`extra="forbid"`) en `backend/app/schemas/` generan de forma determinista **`backend/openapi.json`** (**OpenAPI 3.1.0**: **62 rutas, 71 operaciones, 176 esquemas**).
2. `backend/scripts/generate_dart_models.py` genera `admin_panel/lib/data/models/openapi_models.dart` (1:1 con enumerados, defaults y validaciones).
3. `web_engine/src/types/openapi.ts` mantiene los tipos sincronizados para las islas React y endpoints SSR.
4. La suite `pytest` (`test_openapi_contract.py`) verifica en cada CI que `backend/openapi.json` y `openapi_models.dart` no tengan desviaciones respecto al código Python.

---

## 6. Observabilidad Híbrida y Chaos Engineering

* **Observabilidad `$0/mes`**: logs JSON estructurados con correlación `X-Cloud-Trace-Context`, 5 *Log-based Metrics*, Uptime Check `/healthz`, Pub/Sub con DLQ (y Cloud Function opcional `awb-telegram-alerts`), Dashboard en Cloud Monitoring + JSON importable en **Grafana Cloud Free Tier** vía `awb-grafana-ro-sa`. Ver [`DEPLOYMENT.md §7`](DEPLOYMENT.md#paso-7--observabilidad-híbrida-0mes-grafana-cloud-free-tier--monitor).
* **Chaos Engineering (`/chaos`)**: 3 experimentos ejecutables en modo `--mode inprocess` (CI) o `--mode live` (Locust HTTP) para verificar corte `HTTP 429` sin degradar `studio.`, apertura de *Circuit Breaker* con `0` errores `5xx` ante caída de Ollama y captura de fallos `500` hasta Telegram. Ver [`chaos/README.md`](../chaos/README.md).
