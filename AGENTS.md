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
* **Modelos Centrales de Dominio**:
  * `SiteBlueprint`: Plan generado por el agente `/plan` (secciones, colecciones BD, índices RAG y asignación de motores).
  * `InferenceBinding`: Configuración del motor de inferencia por widget (proveedor, cuota, rate-limit, fallback y caché).
  * `SiteSpec`: Especificación validada y publicada de la web lista para renderizarse o exportarse.

---

## 3. Arquitectura de Inferencia Dual (Control Plane vs. Data Plane)
* **Plano de Control (Admin - Flutter Web)**:
  * Solo para el administrador. Se utiliza para `/plan` y construcción de sitios con modelos potentes (Gemini Pro, Claude, Ollama local o BYOK).
* **Plano de Datos (Visitantes - Webs Públicas)**:
  * Las cuotas y claves de los visitantes están **estrictamente aisladas** del Plano de Control.
  * **Modelos de Decisión "System 1" (`Gemini Decisions API` [`gemini-decision-1`] / `Clef` en Cloudflare Workers AI / `Jev`)**: Se utilizan para clasificaciones cerradas, routing, rúbricas (`score`), selección única (`choice`) y comprobaciones booleanas (`noul`) con evaluación paralela en una sola pasada (~50–200 ms), probabilidades calibradas y **0 tokens de salida facturados** (`client.decisions.create` en `google-genai` `v1beta`).
  * **Modelos Generativos "System 2" (`Gemini Flash` / `Local` / `BYOK`)**: Solo para redacción de texto abierto o síntesis RAG (ej. generar un CV adaptado en PDF). Se usa el SDK oficial `google-genai` con interruptor `USE_VERTEX_AI=true|false` para alternar sin cambios de código entre **Vertex AI** (créditos iniciales GCP + IAM) y **Google AI Studio** (Free Tier perpetuo).
  * **Motor Base de Datos (0 Tokens)**: Secciones repetitivas (ej. `projects` o `news`) se consultan directamente en Firestore sin invocar LLMs en tiempo de visita.
  * **Detección Serverless (`ETag` + `SHA-256`)**: Evitar recalcular embeddings si el texto limpio de una fuente (`markdown.new`) no ha variado.

---

## 4. Servidor MCP (Model Context Protocol)
* **Framework**: Implementado mediante **FastMCP** (`mcp.server.fastmcp`).
* **Transporte**: Montado como aplicación ASGI sobre **Server-Sent Events (SSE)** en la ruta `/mcp/sse` de FastAPI (`app.mount("/mcp", ...)`).
* **Seguridad**: Protegido obligatoriamente mediante cabecera `Authorization: Bearer <MCP_ADMIN_TOKEN>`.
* **Reutilización**: Los tools MCP llaman directamente a los mismos servicios (`SiteService`, `RAGService`, `SyncService`) que la API REST.
* **Auditoría**: Cualquier acción ejecutada vía MCP (ej. sincronizar un sitio o consultar el RAG) dispara una alerta automática a **Telegram**.

---

## 5. Frontends y Presentación
* **Panel de Control Admin (`/admin_panel`)**:
  * Implementado en **Flutter Web** (solo Web por ahora, compilado como SPA privada con `flutter build web`).
  * Incluye la mesa de diseño interactiva para el `/plan` agéntico, selector manual de motores y subida de multimedia con Signed URLs.
* **Motor Web Público (`/web_engine`)**:
  * Implementado en **Astro + React + Tailwind (shadcn/ui)**.
  * Motor multisitio basado en subdominios/rutas dinámicas con soporte **Multi-idioma (ES / EN)**.
  * Soporte de temas CSS (*Styles Refero*), modo Sandbox `iframe` para HTML libre y exportación completa a paquete `.zip`.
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
* **Fuente de Verdad Arquitectónica**: Consultar `docs/PRD_MASTER.md` para todos los diagramas, esquemas y decisiones de diseño.
* **Registro Vivo**: Al finalizar cada sesión o interacción significativa en el repositorio, el agente **DEBE actualizar el archivo `docs/PROGRESS.md`**, reflejando:
  1. Las tareas completadas y pendientes según el plan.
  2. Los nuevos endpoints creados y esquemas definidos.
  3. Las decisiones técnicas tomadas.
