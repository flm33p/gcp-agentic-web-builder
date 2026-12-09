# Guía de Principios y Reglas Innegociables para Agentes de IA (AGENTS.md)

Este documento contiene las reglas de arquitectura, restricciones técnicas y directrices innegociables del proyecto **AI Web & Portfolio Engine**. Cualquier agente que trabaje en este repositorio DEBE seguir estas reglas de manera estricta.

---

## 1. Filosofía del Proyecto y Restricciones de Coste ($0/mes)
* **Objetivo de Coste**: El proyecto debe operar perpetuamente en la **Capa Gratuita (Free Tier) de GCP y Cloudflare ($0/mes)**.
* **Prohibido Cloud SQL**: No utilizar bases de datos relacionales administradas que no escalen a 0. Usar **GCP Firestore** (NoSQL con Búsqueda Vectorial nativa, 1 GiB y 50k lecturas/día gratis).
* **Cloud Run Escala a Cero**: Contenedores configurados con `min_instance_count = 0` y `cpu_throttling = true`.
* **Prohibido Navegadores Pesados en Backend**: No meter Chromium, Selenium ni Playwright dentro del contenedor de Cloud Run. El contenedor debe mantenerse ligero (256–512 MiB de RAM) para cold-starts de ~1s y consumo nulo.
* **Subida Multimedia**: Usar **Signed URLs** de Cloud Storage generadas desde FastAPI para que el cliente suba vídeos e imágenes directamente a GCS sin saturar la CPU ni el límite de 32 MB de Cloud Run.

---

## 2. Estándares Técnicos del Backend (Python)
* **Versión de Python**: Python 3.12 exclusivamente.
* **Gestor de Paquetes**: Utilizar **`uv`** (astral) para la gestión ultra-rápida y determinista de dependencias (`uv pip`, `pyproject.toml` o `uv.lock`).
* **Tipado Estricto**: Todo el código de FastAPI debe usar **Pydantic v2** (`pydantic.BaseModel`, `Field`, `ConfigDict`) con tipado estricto en todas las entradas y salidas para garantizar contratos `OpenAPI 3.1`.
* **Ejecución de Tests (`pytest`) en Windows**: En Windows, `asyncio` (`WindowsProactorEventLoop._make_self_pipe` -> `socket._fallback_socketpair()`) y `TestClient`/`anyio` abren un `socketpair` local en `127.0.0.1`. Si se ejecuta `pytest` dentro de un sandbox con red/loopback restringido, `socket.accept()` queda bloqueado indefinidamente. Por ello, los agentes en Windows **DEBEN ejecutar `pytest` fuera del sandbox (`BypassSandbox: true`)** (y `backend/pyproject.toml` fija `faulthandler_timeout = 30` para volcar trazas ante cualquier bloqueo). En PowerShell 5 usar `;` o `if ($LASTEXITCODE -eq 0)` en lugar de `&&`.
* **Modelos Centrales de Dominio**:
  * `SiteBlueprint`: Plan del estudio unificado en 1 paso y 4 bloques (`special_sections`, `design_tokens`, conexiones nombradas, `harness_limits` y trazabilidad de ejecución).
  * `InferenceBinding`: Configuración del motor de inferencia por widget/sección especial (proveedor, cuota, rate-limit, fallback, caché y guardarrail `<allowed_task>`).
  * `SiteSpec`: Especificación validada y publicada de la web con bloques híbridos HTML/CSS saneados con `nh3` + `special_slot`s, lista para renderizarse o exportarse (con historial de hasta 10 versiones).
  * `HarnessRunRecord`: Estado persistido con *checkpoints* paso a paso y eventos SSE en tiempo real para cancelación y reanudación.

---

## 3. Arquitectura de Inferencia Dual (Control Plane vs. Data Plane)
* **Plano de Control (Admin - Flutter Web)**:
  * Solo para el administrador en `studio.` mediante **Google Identity Services (OIDC)** + proxy same-origin Node 22 (`admin_panel/proxy/server.mjs`) contra `awb-backend` cerrado (`roles/run.invoker`, sin `allUsers`). Ejecuta el estudio unificado en 1 paso (`POST /api/v1/admin/projects/run`) mediante `HarnessService` (7 pasos vía SSE con `SkillRegistry` de 4 skills `--awb-*` y `harness_validator` con máximo 1 reparación acotada, *checkpoints* y presupuesto `HarnessBudgetLimits`), además de ruta 0-tokens para borradores (`/projects/draft`) y ajustes sin IA (`/projects/apply-config`).
* **Plano de Datos (Visitantes - Webs Públicas)**:
  * Las cuotas y claves de los visitantes están **estrictamente aisladas** del Plano de Control, enrutadas mediante API Routes SSR same-origin en Astro (`/api/sites/*`) con Identity Tokens OIDC y redirección `302` V4 Signed GET para multimedia (`/api/v1/sites/{id}/media/{asset_id}`).
  * **Modelos de Decisión "System 1" (`Gemini Decisions API` [`gemini-decision-1`] / `Clef` en Cloudflare Workers AI [`@cf/cloudflare/clef-flash`] / `Jev` / `Ollama`)**: Se utilizan para clasificaciones cerradas, routing, rúbricas (`score`), selección única (`choice`), comprobaciones booleanas (`noul`), comparador A/B adaptativo y guardarrail de alcance `<allowed_task>` (`fail_open`/`fail_closed`) con evaluación paralela en una sola pasada (~50–200 ms), probabilidades calibradas y **0 tokens de salida facturados** (`client.decisions.create` en `google-genai` `v1beta`).
  * **Modelos Generativos "System 2" (`Gemini AI Studio / Vertex AI` / `Local (Ollama)` / `BYOK`)**: Sin modelos generativos por defecto; cada conexión nombrada o variable de entorno especifica su `model_name` explícitamente. Se usan solo para redacción de texto abierto, síntesis RAG aislada por `section_id` o documentos LaTeX/CV (`RagMode.latex_document`, máximo 1 reparación acotada compilada a PDF en cliente vía WASM). Se usa el SDK oficial `google-genai` con interruptor `USE_VERTEX_AI=true|false` por conexión para alternar sin cambios de código entre **Vertex AI** (créditos iniciales GCP + IAM) y **Google AI Studio** (Free Tier perpetuo).
  * **Motor Base de Datos (0 Tokens)**: Secciones repetitivas y catálogos (`CatalogIsland` en modo manual o `ai_auto`) se consultan directamente en Firestore sin invocar LLMs en tiempo de visita, con editor 1-a-1 y enriquecimiento IA en lote por columna en Control Plane.
  * **Detección Serverless (`ETag` + `SHA-256`) y Parcheo Quirúrgico**: Un único cron horario en Cloud Scheduler (`POST /api/v1/admin/sync/dispatch`) evita recalcular embeddings o invocar el LLM si `markdown.new`/GitHub no han variado, y parchea únicamente bloques `free_html` etiquetados con `source_section_id`.

---

## 4. Servidor MCP (Model Context Protocol)
* **Framework**: Implementado mediante **FastMCP** (`mcp.server.fastmcp`).
* **Transporte**: Montado como aplicación ASGI sobre **Server-Sent Events (SSE)** en la ruta `/mcp/sse` de FastAPI (`app.mount("/mcp", ...)`).
* **Seguridad Zero-Bearer (Cloud Run IAM / OIDC)**: Prohibido `MCP_ADMIN_TOKEN` estático. Autenticado mediante **Google OIDC ID Tokens** (`Authorization: Bearer <OIDC_ID_TOKEN>`) + `roles/run.invoker` IAM sobre `awb-backend` cerrado.
* **Reutilización**: Los 7 tools MCP (`list_sites_status`, `get_site_blueprint`, `query_site_rag` con `section_id`, `trigger_site_sync`, `get_run_trace`, `plan_site`, `create_site`) llaman directamente a los mismos servicios (`SiteService`, `PlannerService`, `RAGService`, `SyncService`) que la API REST.
* **Auditoría**: Cualquier acción ejecutada vía MCP o fallo del *harness* agéntico dispara una alerta automática a **Telegram**.

---

## 5. Frontends y Presentación
* **Panel de Control Admin (`/admin_panel`)**:
  * Implementado en **Flutter Web** (solo Web por ahora, compilado como SPA privada con `flutter build web` y servido tras `admin_panel/proxy/server.mjs`) manteniendo las 5 pestañas (`Crear Proyecto`, `Revisar Planes`, `Mis Sitios Web`, `Monitor`, `Configuración`) y login Zero-Bearer Google OIDC en `studio.` (Demo aislado en `builder.`).
  * Incluye el estudio unificado en 1 paso y 4 bloques (`Crear Proyecto`) con consola SSE en vivo, guardar borradores/aplicar sin IA, secciones especiales repetibles (`0..N`), editor 1-a-1 y lote IA de catálogos, estilos personalizados WCAG AA (`+ Nuevo Estilo`), switch `show_theme_selector` e historial/rollback de versiones en `Mis Sitios Web`.
* **Motor Web Público (`/web_engine`)**:
  * Implementado en **Astro SSR + React + Tailwind (`shadcn/ui`)**.
  * Motor multisitio basado en subdominios/rutas dinámicas con soporte **Multi-idioma (`ES` / `EN`)** (ocultando el selector en sitios monolingües).
  * Sistema de **Design Tokens (`--awb-*`, 8 presets + estilos WCAG AA en Firestore + importador `DESIGN.md`)**, renderizado híbrido de bloques HTML5/CSS saneados con `nh3` + `special_slot`s (`CatalogIsland`, `SemaphoreEvaluator` con score global ponderado y comparador A/B, `RagSynthesisBox` con Markdown rico o editor LaTeX -> PDF WASM sin `window.print()`), modo Sandbox `iframe` para HTML libre y exportación completa a paquete `.zip`.
* **Licencia y Privacidad**: Licencia `MIT` para el código del repositorio; los datos personales y secretos jamás se suben al control de versiones.

---

## 6. DevSecOps y Chaos Engineering
* **Escaneo en CI**:
  * Secretos: `Gitleaks`.
  * SAST Python: `Bandit` y `Ruff`.
  * Dependencias: `pip-audit`.
  * Contenedores e IaC: `Trivy` (escaneo de `Dockerfile` y ficheros `.tf` de Terraform).
* **Despliegue Continuo (CD)**:
  * Autenticación con GCP sin claves estáticas mediante **Workload Identity Federation (OIDC)**.
* **Chaos Testing**:
  * La carpeta `/chaos` contiene scripts ejecutables con **Locust** para verificar picos de tráfico (autoescalado multizona y rate-limiting `HTTP 429`), apagón de IA local (resiliencia del circuit-breaker) e inyección de errores con alertas a Telegram.

---

## 7. Obligación de Memoria y Progreso
* **Fuente de Verdad Arquitectónica**: Consultar `docs/ARCHITECTURE.md` para la arquitectura vigente v4 (los diseños fundacionales históricos se conservan en `docs/archive/PRD_MASTER.md` y `docs/archive/HARNESS_ARCHITECTURE.md`).
* **Registro Vivo**: Al finalizar cada sesión o interacción significativa en el repositorio, el agente **DEBE actualizar el archivo `docs/PROGRESS.md`**, reflejando:
  1. Las tareas completadas y pendientes según el plan.
  2. Los nuevos endpoints creados y esquemas definidos.
  3. Las decisiones técnicas tomadas.
