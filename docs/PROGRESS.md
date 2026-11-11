# Registro Vivo de Progreso y Decisiones Técnicas (PROGRESS.md)

> [!NOTE]
> Este archivo es el checklist vivo del proyecto. Debe actualizarse al final de cada sesión con lo implementado, los endpoints creados y las decisiones técnicas tomadas.

---

## 1. Estado General del Proyecto

* **Fase Actual**: **Setup Inicial completado** (`main` -> `develop`). Listos para iniciar el desarrollo del Backend en **Fase 1: Prototipo Backend en Docker**.
* **Rama Activa**: `develop` (creada desde `main`).
* **Última Actualización**: 11/11/2026.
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
- [ ] **Entorno Backend (`uv`)**:
  - [ ] Configurar entorno backend con `uv` y `pyproject.toml` (FastAPI, Pydantic v2, FastMCP, etc.).
- [ ] **Dockerización Local**:
  - [ ] `Dockerfile` multi-stage optimizado para `/backend` (sin dependencias pesadas, <300 MB).
  - [ ] `docker-compose.yml` para desarrollo local (FastAPI + Emulador Firestore / conexión a Ollama local).
- [ ] **Modelos de Dominio (Pydantic v2)**:
  - [ ] `SiteBlueprint` (esquema del plan: secciones, colecciones de BD, índices RAG y asignación de motores).
  - [ ] `InferenceBinding` (proveedor, cuota, fallback, caché y rate-limiting por widget).
  - [ ] `SiteSpec` (especificación completa de la web generada).
- [ ] **Gateway de Inferencia Dual**:
  - [ ] Conector para Modelos de Decisión "System 1" (`Clef` en Cloudflare Workers AI / `Jev` / fallback calibrado).
  - [ ] Conector para Modelos Generativos "System 2" (`google-genai` con soporte AI Studio/Vertex + Ollama Local + BYOK).
- [ ] **Agente Planeador y Constructor**:
  - [ ] Endpoint `/api/v1/admin/sites/plan` (analiza contexto y devuelve `SiteBlueprint`).
  - [ ] Endpoint `/api/v1/admin/sites/build` (valida el plan aprobado y genera `SiteSpec`).
- [ ] **Servicios Auxiliares**:
  - [ ] Servicio de *Signed URLs* para subida directa de multimedia (imágenes/vídeos) a Cloud Storage.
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
| `GET` | `/health` | Público / Infra | Healthcheck de Cloud Run y estado de proveedores IA | Por implementar |
| `GET` | `/api/v1/admin/sites` | Control Plane | Lista los proyectos web y su estado | Por implementar |
| `POST` | `/api/v1/admin/sites/plan` | Control Plane | Analiza fuentes y genera propuesta `SiteBlueprint` (`/plan`) | Por implementar |
| `POST` | `/api/v1/admin/sites/build` | Control Plane | Construye colecciones BD, indexa RAG y publica el `SiteSpec` | Por implementar |
| `POST` | `/api/v1/admin/sites/{site_id}/sync` | Control Plane | Verifica cambios (`ETag`/`SHA-256`) y actualiza el sitio | Por implementar |
| `POST` | `/api/v1/admin/media/signed-url` | Control Plane | Genera Signed URLs para subida directa de imágenes/vídeos a GCS | Por implementar |
| `POST` | `/api/v1/admin/chaos/trigger-500` | Control Plane | Inyecta error controlado para probar alertas en Telegram | Por implementar |
| `GET` | `/api/v1/sites/{site_id}/spec` | Data Plane | Obtiene el `SiteSpec` publicado de una web (para Astro) | Por implementar |
| `GET` | `/api/v1/sites/{site_id}/collections/{name}` | Data Plane | Consulta filtrada de colecciones BD (ej. `projects`, `news`) a 0 tokens | Por implementar |
| `POST` | `/api/v1/sites/{site_id}/ai-action` | Data Plane | Ejecuta acción de visitante aislada (`Clef`/`Jev` o `Gemini` RAG) | Por implementar |
| `GET/POST` | `/mcp/sse` | Control Plane | Servidor FastMCP sobre SSE para agentes externos (`Claude`/`Cursor`) | Por implementar |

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
