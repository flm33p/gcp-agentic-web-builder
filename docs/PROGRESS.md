# Registro Vivo de Progreso y Decisiones Técnicas (PROGRESS.md)

> [!NOTE]
> Este archivo es el checklist vivo del proyecto. Debe actualizarse al final de cada sesión con lo implementado, los endpoints creados y las decisiones técnicas tomadas.

---

## 1. Estado General del Proyecto

* **Fase Actual**: **Fase 1A completada** (Core, Contratos Pydantic v2, Docker, Dual Inference Gateway y `openapi.json` congelado). Siguiente paso: **Fase 1B** (FastMCP SSE, Telegram Notifier, Signed URLs reales y persistencia Firestore).
* **Rama Activa**: `feature/phase-1a-core-gateways` (creada desde `develop`).
* **Última Actualización**: 16/11/2026.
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
- [ ] **Agente Planeador y Constructor (Fase 1B: Persistencia Firestore & Agentes avanzados)**:
  - [x] Contratos tipados y flujo base en memoria para `/api/v1/admin/sites/plan` y `/api/v1/admin/sites/build`.
  - [ ] Persistencia real en Firestore, integración de fuentes y enriquecimiento agéntico completo (Fase 1B / Fase 2).
- [ ] **Servicios Auxiliares (Fase 1B)**:
  - [ ] Servicio real de *Signed URLs* contra Google Cloud Storage (contrato REST ya congelado en Fase 1A).
  - [ ] Notificador de **Telegram** (alertas operativas, sincronizaciones y errores).
  - [ ] Servidor **FastMCP** montado sobre SSE en `/mcp/sse` con autenticación Bearer.

---

### Fase 2: Ingesta RAG (`ETag`/`SHA-256`), Colecciones Dinámicas en BD y Motor Web (`Astro + React`)
- [ ] **Conectores de Ingesta y Detección de Cambios**:
  - [ ] Extractor oficial de repositorios de GitHub (`README`, estructura, *releases*).
  - [ ] Parser de documentos PDF (CV/LinkedIn) y `.txt`/`.md`.
  - [ ] Extractor web ligero vía `markdown.new` con comprobación de cabeceras `ETag` y hash `SHA-256`.
- [ ] **Motor Web Multisitio (`/web_engine` en Astro + React)**:
  - [ ] Renderizador dinámico por subdominio que lee de Firestore y Cloud Storage.
  - [ ] Sistema de componentes modulares con *Design Tokens* (*Styles Refero*) y soporte multi-idioma (ES/EN).
  - [ ] Modo Sandbox `iframe` para páginas HTML/Tailwind libres.
  - [ ] Exportador de proyectos web a archivo `.zip`.
  - [ ] Endpoint genérico de acciones de visitantes: `/api/v1/sites/{site_id}/ai-action`.

---

### Fase 3: Panel de Control Admin en Flutter Web
- [ ] **Setup de Flutter Web**:
  - [ ] Proyecto Flutter configurado para Web (`flutter build web` / SPA privada).
  - [ ] Sistema de autenticación Admin (OAuth JWT / Firebase Auth).
- [ ] **Vistas del Panel**:
  - [ ] Asistente de Proyectos: Formulario para añadir URLs/repos, subir PDFs y cargar imágenes/vídeos con *Signed URLs*.
  - [ ] Mesa de Diseño `/plan`: Vista visual del `SiteBlueprint` con selectores para cambiar colecciones de BD y motores IA antes de construir.
  - [ ] Dashboard de Monitorización: Métricas de peticiones (Plano Admin vs. Plano Visitantes), estado de proveedores y alertas.

---

### Fase 4: Terraform, CI/CD DevSecOps, Chaos Testing y Dogfooding de los 4 Sitios
- [ ] **Infraestructura como Código (Terraform)**:
  - [ ] Módulos para Cloud Run, Firestore, Cloud Storage, Secret Manager, Cloud Scheduler y Cloud Monitoring.
- [ ] **Pipeline CI/CD en GitHub Actions**:
  - [ ] Gitleaks + Bandit + Ruff + pip-audit + Trivy (Docker y Terraform) + Despliegue OIDC.
- [ ] **Chaos Engineering (`/chaos`)**:
  - [ ] Scripts en Locust para pruebas de carga masiva, caída de IA local y disparo de alertas a Telegram.
- [ ] **Generación de los 4 Sitios Reales (Dogfooding)**:
  - [ ] 1. Portfolio personal con adaptador de CV a ofertas en PDF.
  - [ ] 2. Landing page de un repositorio de GitHub con imágenes y vídeos.
  - [ ] 3. Comparador de portátiles con semáforo calibrado (`Clef`/`Jev`).
  - [ ] 4. Portal de novedades IA con actualización programada por `SHA-256`.

---

## 3. Registro de Endpoints Implementados

| Método | Endpoint | Plano (Control / Data) | Descripción | Estado |
| :--- | :--- | :--- | :--- | :--- |
| `GET` | `/health` | Público / Infra | Healthcheck de Cloud Run, circuitos y cuotas por plano | Implementado (Fase 1A) |
| `POST` | `/api/v1/gateways/decision` | Dual (Control / Data) | Evaluación System 1 (`gemini-decision-1`/`Clef`/`Jev`/fallback) a 0 output tokens | Implementado (Fase 1A) |
| `POST` | `/api/v1/gateways/generative` | Dual (Control / Data) | Síntesis System 2 (`Gemini` AI Studio/Vertex, `Ollama`, `BYOK`) | Implementado (Fase 1A) |
| `POST` | `/api/v1/gateways/embeddings` | Control / RAG | Generación de embeddings densos para Firestore Vector Search | Implementado (Fase 1A) |
| `GET` | `/api/v1/admin/sites` | Control Plane | Lista los proyectos web y su estado | Contrato + Base en memoria (Fase 1A) |
| `POST` | `/api/v1/admin/sites/plan` | Control Plane | Analiza fuentes y genera propuesta `SiteBlueprint` (`/plan`) | Contrato + Base en memoria (Fase 1A) |
| `POST` | `/api/v1/admin/sites/build` | Control Plane | Construye colecciones BD, indexa RAG y publica el `SiteSpec` | Contrato + Base en memoria (Fase 1A) |
| `POST` | `/api/v1/admin/sites/{site_id}/sync` | Control Plane | Verifica cambios (`ETag`/`SHA-256`) y actualiza el sitio | Contrato + Stub (Fase 1A) |
| `POST` | `/api/v1/admin/media/signed-url` | Control Plane | Genera Signed URLs para subida directa de imágenes/vídeos a GCS | Contrato + Stub GCS (Fase 1A) |
| `POST` | `/api/v1/admin/chaos/trigger-500` | Control Plane | Inyecta error controlado para probar alertas en Telegram | Implementado (Fase 1A, alerta TG en 1B) |
| `GET` | `/api/v1/sites/{site_id}/spec` | Data Plane | Obtiene el `SiteSpec` publicado de una web (para Astro) | Implementado sobre registro local (Fase 1A) |
| `GET` | `/api/v1/sites/{site_id}/collections/{name}` | Data Plane | Consulta filtrada de colecciones BD (ej. `projects`, `news`) a 0 tokens | Implementado sobre registro local (Fase 1A) |
| `POST` | `/api/v1/sites/{site_id}/ai-action` | Data Plane | Ejecuta acción de visitante aislada (`gemini-decision-1`/`Clef`/`Jev` o `Gemini` RAG) | Implementado con Gateway Dual (Fase 1A) |
| `GET/POST` | `/mcp/sse` | Control Plane | Servidor FastMCP sobre SSE para agentes externos (`Claude`/`Cursor`) | Por implementar (Fase 1B) |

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
