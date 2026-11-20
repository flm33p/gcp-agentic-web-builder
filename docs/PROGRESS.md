# Registro Vivo de Progreso y Decisiones Técnicas (PROGRESS.md)

> [!NOTE]
> Este archivo es el checklist vivo del proyecto. Debe actualizarse al final de cada sesión con lo implementado, los endpoints creados y las decisiones técnicas tomadas.

---

## 1. Estado General del Proyecto

* **Fase Actual**: **Fase 4 — Bloque 4A completado** (Infraestructura modular Terraform `/infra` $0/mes con 7 módulos, soporte backend 100% Keyless vía `GcpMetadataTokenProvider` + IAM `signBlob`, Dockerfiles no-root para `/web_engine` y `/admin_panel`, aislamiento VPC del Panel Demo y Cloudflare Worker Load Balancer híbrido para `portfolio`). Siguiente paso: **Bloque 4B** (Pipeline CI/CD DevSecOps), **Bloque 4C** (Chaos Testing en `/chaos`) y **Bloque 4D** (Dogfooding de los 4 sitios reales).
* **Rama Activa**: `feature/phase-4-infra-cicd-chaos` (creada desde `develop`).
* **Última Actualización**: 20/11/2026.
* **Coste Proyectado**: $0.00 / mes (100% Free Tier en GCP y Cloudflare).

---

## 2. Checklist de Fases y Tareas

### Paso 0: Memoria Persistente y Documentación Maestra
- [x] Consolidar el PRD y diseño de arquitectura completo en `docs/PRD_MASTER.md`.
- [x] Crear `AGENTS.md` con las reglas innegociables del proyecto (Python 3.12, `uv`, Pydantic v2, $0/mes, Flutter Web, FastMCP) como fuente única de directrices agénticas.
- [x] Inicializar `docs/PROGRESS.md` como checklist vivo y registro de auditoría.

---

### Fase 1: Prototipo en Docker del Backend, Agente `/plan` y Motores de Inferencia
- [x] **Setup Inicial y Estructura del Monorepo (`main` -> `develop`)**:
  - [x] Crear estructura base de carpetas: `/backend`, `/admin_panel`, `/web_engine`, `/infra`, `/chaos`, `/docs` con documentación `README.md` y `.gitkeep`.
  - [x] Añadir `.gitignore` global unificado, plantilla `.env.example` y licencia `MIT` (`LICENSE`).
  - [x] Establecer flujo de ramas Git (`main` -> `develop`).
- [x] **Entorno Backend (`uv`)**:
  - [x] Configurar entorno backend con `uv` (`pyproject.toml` y `uv.lock`, Python 3.12, FastAPI, Pydantic v2, `google-genai>=3.2.0`, `httpx`, `mcp`, `pytest`, `ruff`, `bandit`).
- [x] **Dockerización Local**:
  - [x] `Dockerfile` multi-stage optimizado para `/backend` (`python:3.12-slim` + `uv`, usuario no privilegiado, sin dependencias pesadas).
  - [x] `docker-compose.yml` para desarrollo local (FastAPI + Emulador oficial Firestore + conexión a Ollama local vía `host.docker.internal`).
- [x] **Modelos de Dominio (Pydantic v2)**:
  - [x] `SiteBlueprint` (esquema del plan: secciones, colecciones de BD, índices RAG y asignación de motores).
  - [x] `InferenceBinding` (proveedor, cuota, fallback, caché `SHA-256` y rate-limiting por widget).
  - [x] `SiteSpec` (especificación completa de la web generada, *Styles Refero* e i18n ES/EN).
  - [x] Exportación determinista del contrato congelado `openapi.json` (OpenAPI 3.1.0) en raíz y `/backend/openapi.json`.
- [x] **Gateway de Inferencia Dual (`DualInferenceGateway`)**:
  - [x] Conector System 1 (`DecisionGateway`): **Gemini Decisions API (`gemini-decision-1` vía `google-genai` `v1beta` `decisions.create` con preguntas `noul`, `choice`, `score` y 0 tokens de salida)** + **`Clef`** (Cloudflare Workers AI) + **`Jev` API** + **Fallback Calibrado 100% genérico basado en rúbricas en runtime**.
  - [x] Conector System 2 (`GenerativeGateway`): `google-genai` con selector genérico de modelo `ModelTier` (`low`=`gemini-4-hydrogen` por defecto / `mid`=`gemini-4-argon` / `high`=`gemini-4-carbon`) + selector por modelo `ReasoningEffort` (`minimal`/`low`/`medium`/`high`/`xhigh` vía `ThinkingConfig`, validando que `xhigh`/`minimal` solo aplican a `hydrogen`), interruptor `USE_VERTEX_AI`, Ollama Local (`gemma3:4b`), BYOK (`gpt-6-luna`) y Embeddings (`gemini-embedding-001`).
  - [x] Aislamiento estricto Control Plane vs. Data Plane, Rate Limiter por IP/sitio (`HTTP 429`), caché `SHA-256` (0 tokens en hits) y *Circuit Breaker* con failover automático.
- [x] **Agente Planeador y Constructor (Fase 1B: Persistencia Firestore & Servicios Compartidos)**:
  - [x] Contratos tipados y flujo base en memoria para `/api/v1/admin/sites/plan` y `/api/v1/admin/sites/build`.
  - [x] Persistencia real en Firestore (REST v1 compatible con emulador local de `docker-compose.yml`), extracción de servicios compartidos (`SiteService`, `PlannerService`, `RAGService`, `SyncService`), indexación RAG inicial en `/build` y sincronización delta `ETag`/`SHA-256` (Fase 1B; extractores GitHub/PDF/`markdown.new` en Fase 2).
- [x] **Servicios Auxiliares (Fase 1B)**:
  - [x] Servicio real de *Signed URLs* V4 (`GOOG4-RSA-SHA256`) contra Google Cloud Storage y soporte de emulador local (`MediaService`).
  - [x] Notificador de **Telegram** (`TelegramNotifier`: alertas operativas, `/build`, sincronizaciones, auditoría MCP y error 500 de caos).
  - [x] Servidor **FastMCP** montado sobre SSE en `/mcp/sse` con autenticación Bearer, 4 herramientas PRD y auditoría en Telegram.

---

### Fase 2: Ingesta RAG (`ETag`/`SHA-256`), Colecciones Dinámicas en BD y Motor Web (`Astro + React`)
- [x] **Conectores de Ingesta y Detección de Cambios**:
  - [x] Extractor oficial de repositorios de GitHub (`README`, estructura, *releases*, `If-None-Match`/`ETag` y colección `projects`).
  - [x] Parser de documentos PDF (CV/LinkedIn con extractor puro Python `/FlateDecode`) y `.txt`/`.md`.
  - [x] Extractor web ligero vía `markdown.new` con comprobación de cabeceras `ETag`/`Last-Modified`, limpieza de ruido dinámico y hash `SHA-256` por sección (`chunk_id`), actualizando solo los chunks modificados y la colección `news`.
- [x] **Motor Web Multisitio (`/web_engine` en Astro + React)**:
  - [x] Renderizador dinámico por subdominio/ruta (`resolveTenantFromRequest`) que lee `SiteSpec` y colecciones de Firestore y multimedia de Cloud Storage CDN.
  - [x] Sistema de componentes modulares (islas React `FilterableCardGrid`, `SemaphoreEvaluator`, `RagSynthesisBox`, `MediaGalleryIsland`, `ThemeLocaleToolbar`) con *Design Tokens* (*Styles Refero*: `minimal`, `terminal`, `bento`, `brutalist`) y soporte multi-idioma (ES/EN).
  - [x] Modo Sandbox `iframe` (`SandboxIframeBlock`) con saneo de atributos (`allow-same-origin` bloqueado junto a `allow-scripts`) y CSP estricta.
  - [x] Exportador de proyectos web a archivo `.zip` (PKZIP/CRC-32 en `/web_engine` + endpoint SSR `/api/export/{site_id}.zip` + endpoint backend `GET /api/v1/sites/{site_id}/export.zip`).
  - [x] Endpoint genérico de acciones de visitantes: `/api/v1/sites/{site_id}/ai-action`.

---

### Fase 3: Panel de Control Admin en Flutter Web
- [x] **Setup de Flutter Web**:
  - [x] Proyecto Flutter configurado para Web (`flutter build web` / SPA privada en `/admin_panel` con `pubspec.yaml`, `analysis_options.yaml` estricto y `web/index.html` + `manifest.json`).
  - [x] Sistema de autenticación Admin (`AuthService` y `LoginView` con OAuth JWT / Firebase Auth + `Authorization: Bearer <MCP_ADMIN_TOKEN>` y modo demo offline).
  - [x] Generador determinista de modelos Dart 1:1 desde `backend/openapi.json` (`backend/scripts/generate_dart_models.py`, `admin_panel/tool/generate_openapi_models.dart` y `admin_panel/lib/data/models/openapi_models.dart` verificados por contrato en `pytest`).
- [x] **Vistas del Panel**:
  - [x] Asistente de Proyectos (`ProjectWizardView`): Selector de plantillas de los 4 casos de uso PRD, gestor de fuentes heterogéneas (`github_repo`, `pdf_document`, `markdown_url`, `raw_text`, `media_asset`) y subida directa a GCS con *Signed URLs* (`POST /api/v1/admin/media/signed-url` + `PUT` directo).
  - [x] Mesa de Diseño `/plan` (`PlanDesignerView`): Vista visual e interactiva del `SiteBlueprint` con selectores manuales de tema (*Styles Refero*), colecciones Firestore, índices RAG, estrategias de almacenamiento y motores IA (`DATABASE_ONLY`, `DECISION_MODEL`, `GENERATIVE_RAG`, `SCHEDULED_EXTRACTOR`) con `ModelTier` y `ReasoningEffort` validados antes de construir (`POST /api/v1/admin/sites/build`).
  - [x] Dashboard de Monitorización (`MonitoringDashboardView`): Métricas aisladas Control Plane vs. Data Plane, estado de proveedores y *Circuit Breakers*, disparo de sync `ETag`/`SHA-256`, inspector `SiteSpec`, descarga `.zip` y prueba de alerta Telegram (`/api/v1/admin/chaos/trigger-500`).
  - [x] Corrección de imports relativos MVVM, parámetros `NavigationDestination.label` en `app.dart` y escape en `generate_openapi_models.dart`, verificando `flutter analyze` (0 errores), `flutter test` (6/6 tests OK) y `flutter build web --release`.
  - [x] **Rediseño UX y Bóveda de Seguridad de API Keys (Pre-Fase 4)**:
    - [x] Pestaña **Configuración (`ConfigurationView`)** y servicio backend **`SecretVaultService`**: cifrado en reposo **AES-256-GCM** (PBKDF2-HMAC-SHA256 120k iteraciones + nonce aleatorio de 96 bits + AAD), lectura cero en texto plano (solo preview enmascarada `AIza••••••••4321` y huella `sha256:...`), destino seleccionable (`backend_local`, `gcp`, `cloudflare`, `hybrid_sync`) y fecha de expiración (`expires_at`) con purga automática en cada operación.
    - [x] Rediseño de **Crear Proyecto (`ProjectWizardView`)**: plantilla por defecto **`0. Vacío`**, auto-detección de fuentes de contexto (zona Drag & Drop + campo de texto único que clasifica automáticamente `github_repo`, `pdf_document`, `markdown_url` o `raw_text`), zona de subida multimedia con *Signed URLs* V4 **sin campos de texto** que integra automáticamente las imágenes/vídeos en `SiteSpec.media_catalogue` y en la sección `sec-media` (`MediaGalleryIsland`), y botón **`Generar Plan de Arquitectura` al final**.
    - [x] Rediseño de **Revisar Plan (`PlanDesignerView`)**: tarjeta de **Previsualización Interactiva de Temas (`ThemePreviewCard`)** (*Styles Refero* extensible para futuros temas), gestor visual de secciones recomendadas por la IA (`catalog_db`, `decision_evaluator`, `rag_assistant`, `media_gallery`, `sandbox_html`) con selectores manuales filtrados según lo habilitado en `Configuración`, y botón **`Aprobar Plan y Publicar Web` al final**.
    - [x] Topología de producción multi-cloud (`DeploymentTarget`: `gcp_primary` por defecto, `hybrid_load_balanced` entre GCP y Cloudflare para `portfolio`, y flag `demo_panel_isolated_network`).
    - [x] Verificación local E2E en vivo (`uvicorn` HTTP + `pytest` 29/29 + `ruff` + `bandit` + `web_engine.test.ts` 6/6 en Node 24): corregida paridad de `deployment_target` en `FALLBACK_SITE_SPECS` (`web_engine/src/lib/api-client.ts`) y resiliencia ante `NO_PROXY=[::1]` (`httpx.InvalidURL` -> `trust_env=False`) en `GenerativeGateway` y `DecisionGateway`.
    - [x] Verificación Flutter Web con SDK 3.50.0 (`flutter analyze` 0 errores, `flutter test` 6/6 PASSED, `flutter build web --release --no-web-resources-cdn` OK): corregido acceso estático en `PlanAndBuildUseCase` (`autoDetectContextSourceType`/`inferMediaMimeType`) y overflow horizontal en `AdminTagChip`.
    - [x] Ampliación de `AdminSettingsPayload`, `SecretVaultService` y `ConfigurationView` para exponer `byok_openai_base_url` (endpoints OpenAI-compatibles: OpenRouter, Groq, DeepSeek, proxy propio) y `jev_api_url` (System 1 Jev), regenerando `openapi.json`, `backend/openapi.json` y `openapi_models.dart` con todos los tests (`pytest` 29/29, `flutter test` 6/6) en verde.
    - [x] **Sondeo de Endpoints, Selección Dinámica de Modelos/Esfuerzo por Endpoint y Ollama System 1**:
      - [x] Añadido `DecisionProvider.OLLAMA_LOCAL` (`ollama_local`) en [`backend/app/schemas/common.py`](file:///home/antigravity/flm33p/gcp-agentic-web-builder/backend/app/schemas/common.py) y [`DecisionGateway._evaluate_ollama`](file:///home/antigravity/flm33p/gcp-agentic-web-builder/backend/app/gateways/decision_gateway.py) para evaluaciones System 1 (`noul`/`choice`/`score`) locales en JSON determinista con `output_tokens=0` y failover automático a `calibrated_fallback`.
      - [x] Implementado [`EndpointCatalogService`](file:///home/antigravity/flm33p/gcp-agentic-web-builder/backend/app/services/endpoint_catalog_service.py) y el endpoint `POST /api/v1/admin/endpoints/probe` (`EndpointProbeRequest` / `EndpointProbeResponse` / `DiscoveredModelInfo`) para probar conectividad, latencia, smoke test y descubrir modelos con `supported_efforts` filtrados por proveedor/modelo (`supported_efforts_for_model`).
      - [x] Integrado en Flutter Web (`ConfigurationView`, `ProjectWizardView`, `PlanDesignerView`), actualizados `openapi.json`, `openapi_models.dart`, `pytest` (32/32 OK, `ruff` y `bandit` limpios) y `flutter test` (7/7 OK).
    - [x] **Aislamiento Obligatorio del Panel Demo (2 URLs en Fase 4) y Selector Real de Archivos Simplificado**:
      - [x] `demo_panel_isolated_network` forzado siempre a `True` en `AdminSettingsPayload` (`backend/app/schemas/api.py`), `SecretVaultService` y `ConfigurationViewModel`, mostrando tarjeta bloqueada `SIEMPRE ACTIVO · 2 URLs en Fase 4` en `ConfigurationView` (garantizando 2 URLs independientes al desplegar en Fase 4: Panel Admin Privado vs. Panel Demo aislado).
      - [x] Selector de archivos real para Web (`admin_panel/lib/ui/core/utils/web_file_picker.dart` con `package:web` + `<input type="file">` múltiple + *drag-and-drop* nativo de archivos del SO) y tarjeta unificada/simplificada `2. Fuentes y Multimedia (Auto-Detección)` en `ProjectWizardView` (`ingestLocalFiles`: auto-clasifica PDFs e imágenes/vídeos por Signed URLs V4 y texto `.md`/`.txt` a RAG).

---

### Fase 4: Terraform, CI/CD DevSecOps, Chaos Testing y Dogfooding de los 4 Sitios
- [x] **Onboarding Seguro y Pre-requisitos IAM GCP**:
  - [x] Documentar la guía de onboarding *keyless* en local (`docs/GCP_SECURE_ONBOARDING.md` y `docs/GCP_SECURE_ONBOARDING_GUIDE.pdf` ignorados en Git, modelo 2 cuentas *Break-Glass* / *Dev*, mínimo privilegio IAM para `terraform-deployer` y *Service Account Impersonation* sin claves JSON).
  - [x] Completar Paso D (2 cuentas GCP + `Impersonation`, ADC, bucket privado remoto `tfstate` en `us-central1`, `terraform init` y `terraform plan` limpio con 58 recursos GCP tras ajuste en `infra/providers.tf`).
  - [x] Ejecutar `terraform apply` completo (versiones Secret Manager + 58 recursos GCP + `enable_cloudflare = true` con portfolio en raíz `@`/`www`, `api_edge_url` en GCP Cloud Run y Worker proxy para subdominios).
- [x] **Infraestructura como Código (Terraform — Bloque 4A)**:
  - [x] 7 módulos en `/infra/modules` (`gcp_iam_oidc`, `gcp_storage`, `gcp_firestore`, `gcp_secrets_registry`, `gcp_cloud_run`, `gcp_ops`, `cloudflare_edge`) para Cloud Run v2 (4 servicios con `min_instance_count = 0` y `cpu_idle = true`), Firestore Native + índice vectorial, GCS endurecido (`UBLA` + `public_access_prevention = "enforced"` + CORS + Lifecycle), Secret Manager + Artifact Registry, Cloud Scheduler + Monitoring + Billing Budget condicional, Workload Identity Federation (OIDC) para GitHub Actions, **2 URLs separadas** (Admin Privado + Demo en VPC aislado con *Direct VPC Egress* $0/mes) y Load Balancer híbrido $0/mes vía Cloudflare Worker (`hybrid_lb.js`) + Pages + Zero Trust Access.
  - [x] Soporte 100% Keyless en backend (`backend/app/services/gcp_auth.py`, `MediaService.generate_signed_urls_async` vía IAM `signBlob`, `FirestoreRepository` vía Metadata Server OAuth2) y Dockerfiles endurecidos no-root en `web_engine/Dockerfile` y `admin_panel/Dockerfile` + `nginx.conf`.
- [ ] **Pipeline CI/CD en GitHub Actions**:
  - [ ] Gitleaks + Bandit + Ruff + pip-audit + Trivy (Docker y Terraform) + Despliegue OIDC.
- [ ] **Chaos Engineering (`/chaos`)**:
  - [ ] Scripts en Locust para pruebas de carga masiva, caída de IA local y disparo de alertas a Telegram.
- [ ] **Generación de los 4 Sitios Reales (Dogfooding)**:
  - [ ] 1. Portfolio personal con adaptador de CV a ofertas en PDF (Load Balancer GCP + Cloudflare).
  - [ ] 2. Landing page de un repositorio de GitHub con imágenes y vídeos.
  - [ ] 3. Comparador de portátiles con semáforo calibrado (`Clef`/`Jev`).
  - [ ] 4. Portal de novedades IA con actualización programada por `SHA-256`.

---

## 3. Registro de Endpoints Implementados

| Método | Endpoint | Plano (Control / Data) | Descripción | Estado |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/health` | Público / Infra | Healthcheck de Cloud Run, circuitos y cuotas por plano | Implementado (Fase 1A) |
| `POST` | `/api/v1/gateways/decision` | Dual (Control / Data) | Evaluación System 1 (`gemini-decision-1`/`Clef`/`Jev`/`Ollama`/fallback) a 0 output tokens | Implementado (Fase 1A/3) |
| `POST` | `/api/v1/gateways/generative` | Dual (Control / Data) | Síntesis System 2 (`Gemini` AI Studio/Vertex, `Ollama`, `BYOK`) | Implementado (Fase 1A) |
| `POST` | `/api/v1/gateways/embeddings` | Control / RAG | Generación de embeddings densos para Firestore Vector Search | Implementado (Fase 1A) |
| `GET` | `/api/v1/admin/sites` | Control Plane | Lista los proyectos web y su estado | Implementado con Firestore + hidratación en frío (Fase 1B) |
| `POST` | `/api/v1/admin/sites/plan` | Control Plane | Analiza fuentes/multimedia y genera propuesta `SiteBlueprint` (`/plan`) | Implementado (`PlannerService` + detección dinámica de secciones, Fase 1B/3) |
| `POST` | `/api/v1/admin/sites/build` | Control Plane | Construye colecciones BD, indexa RAG, extrae catálogo multimedia y publica `SiteSpec` | Implementado (`SiteService` + Firestore + RAG + Telegram, Fase 1B/3) |
| `POST` | `/api/v1/admin/sites/{site_id}/sync` | Control Plane | Verifica cambios (`ETag`/`SHA-256`) y actualiza el sitio | Implementado (`SyncService` + Firestore + Telegram, Fase 1B) |
| `POST` | `/api/v1/admin/media/signed-url` | Control Plane | Genera Signed URLs para subida directa de imágenes/vídeos a GCS | Implementado (`MediaService` Signed URLs V4 + emulador, Fase 1B) |
| `GET` | `/api/v1/admin/settings` | Control Plane | Devuelve preconfiguración técnica y estado enmascarado de API keys (purga expiradas) | Implementado (`SecretVaultService`, Fase 3) |
| `PUT` | `/api/v1/admin/settings` | Control Plane | Actualiza opciones técnicas preconfiguradas, proveedores habilitados y topología | Implementado (`SecretVaultService`, Fase 3) |
| `POST` | `/api/v1/admin/settings/secrets` | Control Plane | Cifra API key con AES-256-GCM en el destino elegido con expiración opcional | Implementado (`SecretVaultService`, Fase 3) |
| `DELETE` | `/api/v1/admin/settings/secrets/{secret_key}` | Control Plane | Purga permanentemente una API key de la bóveda y del runtime | Implementado (`SecretVaultService`, Fase 3) |
| `POST` | `/api/v1/admin/endpoints/probe` | Control Plane | Sondea conectividad, latencia, smoke test y catálogo de modelos/esfuerzos por endpoint | Implementado (`EndpointCatalogService`, Fase 3) |
| `POST` | `/api/v1/admin/chaos/trigger-500` | Control Plane | Inyecta error controlado para probar alertas en Telegram | Implementado con alerta real a Telegram (Fase 1B) |
| `GET` | `/api/v1/sites/{site_id}/spec` | Data Plane | Obtiene el `SiteSpec` publicado de una web (para Astro) | Implementado sobre Firestore + caché local (Fase 1B) |
| `GET` | `/api/v1/sites/{site_id}/export.zip` | Data Plane | Empaqueta `SiteSpec`, colecciones y *Styles Refero* en un `.zip` descargable | Implementado (Fase 2) |
| `GET` | `/api/v1/sites/{site_id}/collections/{name}` | Data Plane | Consulta filtrada de colecciones BD (ej. `projects`, `news`) a 0 tokens | Implementado sobre Firestore + caché local a 0 tokens (Fase 1B) |
| `POST` | `/api/v1/sites/{site_id}/ai-action` | Data Plane | Ejecuta acción de visitante aislada (`gemini-decision-1`/`Clef`/`Jev`/`Ollama` o `Gemini` RAG) | Implementado con Gateway Dual y RAG Firestore (Fase 1A/1B/3) |
| `GET/POST` | `/mcp/sse` | Control Plane | Servidor FastMCP sobre SSE para agentes externos (`Claude`/`Cursor`) | Implementado (FastMCP SSE + JSON-RPC + Bearer Auth + Telegram Audit, Fase 1B) |

---

## 4. Registro de Decisiones Técnicas Tomadas (ADR Summary)

* **ADR-001 (0$/mes Cloud Architecture)**: Se descarta Cloud SQL a favor de **Firestore (NoSQL + Vector Search nativo)** para mantener coste $0 permanente.
* **ADR-002 (Inference Splitting)**: Se dividen estrictamente las cuotas del Plano de Control (Admin) del Plano de Datos (Visitantes).
* **ADR-003 (Decision Models vs. LLMs)**: Para rúbricas y clasificaciones (ej. semáforo de portátiles) se integran **Modelos de Decisión System-1 (`Clef` en Cloudflare Workers AI / `Jev`)** para evaluaciones paralelas en ~50–200 ms con probabilidades calibradas.
* **ADR-004 (Signed URLs para Multimedia)**: Las imágenes y vídeos se suben directamente desde Flutter Web a Cloud Storage usando Signed URLs generadas por FastAPI, evitando saturar Cloud Run.
* **ADR-005 (Flutter Web Only)**: El Panel de Control en Flutter se compila inicialmente como **SPA Web (`flutter build web`)**, postergando ejecutables nativos para fases futuras.
* **ADR-006 (Agente `/plan` y Colecciones Dinámicas)**: Antes de construir una web, el agente `/plan` propone un `SiteBlueprint` recomendando qué secciones deben usar colecciones estructuradas en Firestore (ej. `projects`), cuáles búsqueda vectorial RAG y qué motor IA asignar a cada widget.
* **ADR-007 (FastMCP sobre SSE)**: El servidor MCP se monta como sub-aplicación ASGI sobre SSE en `/mcp/sse`, protegido con `Bearer Token`, reutilizando los servicios internos y auditando cada acción en Telegram.
* **ADR-008 (Monorepo Setup & Git Flow `main` -> `develop`)**: Se establece la estructura base del monorepo (`/backend`, `/admin_panel`, `/web_engine`, `/infra`, `/chaos`, `/docs`), un `.gitignore` integral multi-stack y la transición de trabajo activo a la rama `develop` siguiendo *Conventional Commits*, consolidando `AGENTS.md` como única fuente de verdad para reglas agénticas.
* **ADR-009 (Gemini Decisions API `gemini-decision-1` & Contrato Congelado `openapi.json`)**: Se integra la nueva **Gemini Decisions API (`gemini-decision-1` en `google-genai>=3.2.0`, `v1beta` `client.aio.decisions.create`)** como motor System 1 principal junto a `Clef` (Cloudflare Workers AI), `Jev` API y un `CalibratedFallback` offline, soportando preguntas tipadas `noul`, `choice` y `score` con **0 tokens de salida facturados**. Asimismo, se congelan los contratos estrictos Pydantic v2 (`extra="forbid"`) y se exporta de forma determinista el contrato `openapi.json` (OpenAPI `3.1.0`) en la raíz del repositorio y en `backend/openapi.json` antes de iniciar los frontends en Astro y Flutter.
* **ADR-010 (Separación `ModelTier` `low`/`mid`/`high` + `ReasoningEffort` por Modelo y Fallback Agnóstico de Dominio)**: Se sustituyen los identificadores de modelos obsoletos por `GEMINI_MODEL_LOW=gemini-4-hydrogen` (defecto), `GEMINI_MODEL_MID=gemini-4-argon`, `GEMINI_MODEL_HIGH=gemini-4-carbon`, `gemini-embedding-001`, `gemma3:4b` (Ollama) y `gpt-6-luna` (BYOK). Se separa la selección de modelo (`ModelTier`: `low`/`mid`/`high`) del esfuerzo de razonamiento por modelo (`ReasoningEffort`: `minimal`/`low`/`medium`/`high`/`xhigh` mapeado a `google.genai.types.ThinkingConfig`), validando en Pydantic que `xhigh` y `minimal` solo puedan aplicarse a `hydrogen` (mientras `argon` y `carbon` aceptan `low`/`medium`/`high`). En `DecisionGateway`, se eliminan los hints de dominio hardcodeados (`_POSITIVE_HINTS`/`_NEGATIVE_HINTS`) para que la evaluación dependa exclusivamente de las directrices definidas en tiempo de ejecución.
* **ADR-011 (Servicios Compartidos, Persistencia Firestore REST v1, Signed URLs V4 y FastMCP SSE en `/mcp/sse`)**: Se extraen los servicios de dominio compartidos en `backend/app/services/` (`SiteService`, `PlannerService`, `RAGService`, `SyncService`, `MediaService` y `TelegramNotifier`) consumidos de forma unificada por la API REST y por el servidor MCP. La persistencia en Firestore utiliza un cliente ligero asíncrono REST v1 (`FirestoreRepository`) compatible con el emulador de `docker-compose.yml` (`FIRESTORE_EMULATOR_HOST`) y GCP manteniendo la huella del contenedor por debajo de 512 MiB sin dependencias gRPC pesadas. `MediaService` firma URLs PUT de GCS V4 (`GOOG4-RSA-SHA256`) mediante `cryptography` con soporte para `GCS_EMULATOR_HOST`. El servidor MCP (`mcp>=2.0` `MCPServer` con shim `mcp.server.fastmcp`) se monta en `/mcp/sse` protegido con `Authorization: Bearer <MCP_ADMIN_TOKEN>` en tiempo constante y audita cada ejecución en Telegram.
* **ADR-012 (Ingesta RAG Serverless en Dos Etapas `ETag` + `SHA-256` por Chunk y Motor Web `/web_engine` en Astro + React)**: En `backend/app/services/ingestion_service.py` se implementan los conectores ligeros `GitHubRepoExtractor` (API v3 con `If-None-Match` y extracción de `README`, árbol de ficheros y *releases*), `DocumentParser` (parser PDF puro en Python con descompresión `zlib` `/FlateDecode` y operadores `BT...ET`/`Tj`/`TJ` sin dependencias pesadas ni Chromium, además de `.txt`/`.md`) y `MarkdownUrlExtractor` (`markdown.new` con limpieza de ruido dinámico `clean_dynamic_noise`). `SiteService.sync_site` ejecuta comprobación en dos etapas (HTTP `304 Not Modified` y comparación `SHA-256` por `chunk_id`) recomputando embeddings únicamente para los fragmentos modificados y actualizando las colecciones `projects` y `news` en Firestore. En `/web_engine` se construye el motor multisitio **Astro + React + Tailwind** tipado 1:1 contra `backend/openapi.json`, con resolución dinámica por subdominio (`resolveTenantFromRequest`), soporte bilingüe `ES/EN`, 4 temas *Styles Refero* intercambiables en 1 clic, modo Sandbox `iframe` con saneo estricto de `allow-same-origin` + CSP, y exportador `.zip` PKZIP/CRC-32 sin dependencias nativas.
* **ADR-013 (Panel Admin Flutter Web MVVM en `/admin_panel` y Generador Determinista Dart 1:1 desde `backend/openapi.json`)**: Se implementa el Panel de Control privado en Flutter Web (`/admin_panel`) siguiendo arquitectura MVVM (`data/models`, `data/services`, `data/repositories`, `domain/use_cases`, `ui/core`, `ui/features/{auth,project_wizard,plan_designer,monitoring}`) con layout adaptativo (`LayoutBuilder` con `NavigationRail` en escritorio y `NavigationBar` en pantallas compactas). Para evitar deriva de contratos entre Python y Dart, se crean los generadores deterministas `backend/scripts/generate_dart_models.py` y `admin_panel/tool/generate_openapi_models.dart` que producen `admin_panel/lib/data/models/openapi_models.dart` con todos los enumerados, modelos, `fromJson`/`toJson`/`copyWith` y la validación `validateModelAndEffort` idénticos a `backend/openapi.json` y validados automáticamente mediante `test_dart_openapi_models_match_backend_openapi_schema` en `pytest`. El cliente `AdminApiClient` soporta subida binaria `PUT` directa a *Signed URLs* V4 de GCS sin enviar `Authorization` ni saturar Cloud Run, autenticación OAuth JWT / Bearer Token + modo demo offline de los 4 sitios PRD, edición interactiva en la Mesa de Diseño `/plan` y pruebas completas (`openapi_models_test.dart`, `admin_repository_test.dart`, `widget_test.dart`).
* **ADR-014 (Bóveda de Secretos Cifrada AES-256-GCM con Expiración Automática, Rediseño de `Crear Proyecto` / `Revisar Plan` / `Configuración` y Topología Multi-Cloud)**: Para minimizar las variables de arranque en `.env` (limitadas a GCP base + `MCP_ADMIN_TOKEN` + `SECRET_VAULT_KEY`), se implementa `SecretVaultService` (`backend/app/services/secret_vault_service.py`) que cifra todas las API keys de IA, Cloudflare, GitHub y Telegram en reposo mediante **AES-256-GCM autenticado** (clave derivada con PBKDF2-HMAC-SHA256 a 120.000 iteraciones + nonce aleatorio de 96 bits + `secret_key` como AAD), impide cualquier lectura en texto plano (exponiendo únicamente vista enmascarada irreversible y huella `sha256:`), permite elegir el backend de almacenamiento (`backend_local`, `gcp`, `cloudflare`, `hybrid_sync`) y purga automáticamente las claves vencidas (`expires_at`) tanto de almacenamiento como de memoria en cada operación. En el Panel de Control se renombran y reestructuran las vistas en **`Crear Proyecto`** (plantilla `0. Vacío` por defecto, auto-detección de fuentes Drag & Drop + texto, subida multimedia sin campos de texto integrada por la IA en `MediaGalleryIsland` y botón `Generar Plan` al final), **`Revisar Plan`** (previsualización interactiva de temas *Styles Refero* en `ThemePreviewCard`, gestor de secciones recomendadas por IA con selectores filtrados desde `Configuración` y botón `Aprobar Plan` al final) y **`Configuración`** (bóveda de claves, preconfiguración técnica y topología `gcp_primary` / `hybrid_load_balanced` para `portfolio` / `demo_panel_isolated_network`).
* **ADR-015 (Catálogo Dinámico de Modelos y Esfuerzos por Endpoint, Sondeo `POST /api/v1/admin/endpoints/probe` y Ollama Local como Proveedor System 1)**: Se desacopla la elección de modelo y `ReasoningEffort` respecto a una lista fija: `EndpointCatalogService` consulta dinámicamente los endpoints configurados (`ollama_local` vía `/api/tags`, `byok_openai_compatible` vía `/models`, `gemini_ai_studio`/`gemini_decisions` vía `/v1beta/models`, `cloudflare_clef`, `jev_api` y `calibrated_fallback`) devolviendo modelos disponibles, estado HTTP, latencia, resultado opcional de *smoke test* y `supported_efforts` filtrados por proveedor y modelo (`supported_efforts_for_model`). Asimismo, se incorpora `DecisionProvider.OLLAMA_LOCAL` (`ollama_local`) en `DecisionGateway` para ejecutar evaluaciones calibradas `noul`/`choice`/`score` localmente en formato JSON determinista (`temperature=0.0`, `output_tokens=0`) manteniendo failover hacia `calibrated_fallback` (heurística local determinista sin red ni tokens para continuidad de servicio cuando el proveedor primario o el circuit-breaker falla).
* **ADR-016 (Infraestructura Terraform Modular $0/mes, Autenticación GCP 100% Keyless vía Metadata Server + IAM `signBlob`, Direct VPC Egress y Cloudflare Worker LB)**: Para garantizar despliegue productivo a $0/mes sin ninguna clave JSON estática de Service Account, se introduce `GcpMetadataTokenProvider` (`backend/app/services/gcp_auth.py`), habilitando en Cloud Run la autenticación OAuth2 del Metadata Server tanto en `FirestoreRepository` como en `MediaService.generate_signed_urls_async` (firmando *Signed URLs* V4 de GCS mediante `iamcredentials.googleapis.com:signBlob` con `roles/iam.serviceAccountTokenCreator` sobre la propia `sa-backend`). En `/infra` se estructuran 7 módulos Terraform (`gcp_iam_oidc` con OIDC para GitHub Actions, `gcp_storage` con UBLA + `public_access_prevention = "enforced"` + Lifecycle, `gcp_firestore` con índice vectorial `rag_chunks`, `gcp_secrets_registry`, `gcp_cloud_run` con 4 servicios `min_instance_count = 0`/`cpu_idle = true` y `demo-admin-panel` aislado con **Direct VPC Egress** sin conector Serverless de pago, `gcp_ops` y `cloudflare_edge`), junto a un **Cloudflare Worker Load Balancer** (`hybrid_lb.js`, 100k req/día gratis vs. ~$18/mes de GCP Cloud LB o ~$5/mes de Cloudflare LB) con failover automático entre GCP Cloud Run y Cloudflare Pages y protección Zero Trust Access sobre `admin.<dominio>`. Asimismo, se añaden los Dockerfiles multi-stage no-root `web_engine/Dockerfile` y `admin_panel/Dockerfile` + `admin_panel/nginx.conf`.

