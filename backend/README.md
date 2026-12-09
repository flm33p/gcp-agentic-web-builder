# Backend API & Agentic Harness Engine (`/backend`)

Servicio central en **Python 3.12** gestionado con **`uv`**, construido sobre **FastAPI**, **Pydantic v2** y **FastMCP** (`< 512 MiB RAM`, escala a cero en Cloud Run v2).

---

## Responsabilidades Actuales (v4 · ADR-063)

- **Harness Agéntico Nativo por SSE (`HarnessService`)**: pipeline acotado de 7 pasos (`timeout = 1800s` + relevo automático `HANDOFF`), `SkillRegistry` bajo demanda (`modern-ui-web`, `system1-rubric`, `latex-cv`, `catalog-multimodal`), marcado delimitado 1-shot (`<!-- AWB_BLOCK -->`), saneo HTML5 con **Rust `nh3`**, validador determinista a 0 tokens con máximo 1 reparación, iteración quirúrgica (`<!-- AWB_PATCH -->`), vía rápida 0-tokens (`apply-config`) y rollback de hasta 10 versiones.
- **Gateway de Inferencia Dual (`DualInferenceGateway`)**:
  - *Control Plane (Admin)*: conexiones nombradas independientes cifradas en `SecretVaultService` (`AES-256-GCM` en Firestore).
  - *Data Plane (Visitantes)*:
    - **System 1 (`DecisionGateway`)**: `Gemini Decisions API` (`gemini-decision-1` en `google-genai`), `Clef` en Cloudflare Workers AI, **Ollama nativo (`POST /v1/systemone`)**, `Jev` API y fallback calibrado (`0` tokens de salida, preguntas `noul`/`choice`/`score`).
    - **System 2 (`GenerativeGateway`)**: Pool multi-modelo de hasta **3 conexiones** (rotación *round-robin*, *circuit breaker*, caché LRU/TTL `SHA-256`) sobre Google AI Studio / Vertex AI (`USE_VERTEX_AI`), Ollama o BYOK OpenAI-Compatible, más búsqueda vectorial aislada por `(site_id, section_id)`.
- **Seguridad Zero-Bearer y Passkeys WebAuthn**: `awb-backend` cerrado (`roles/run.invoker`, sin `allUsers`), Passkeys zero-config (`PasskeyService` con `HKDF-SHA256` → `Ed25519` y CBOR estricto), guardarraíles `<allowed_task>` + `scrub_output` (`DataPlaneGuardrailService`) y `SafeWebContextService` anti-SSRF.
- **Ingesta Serverless, Traducción y Multimedia**: conectores GitHub (`ETag`), `markdown.new` (`SHA-256`), descarga autenticada de **PDFs privados en GCS + `pypdf`**, **Google Cloud Translation API v3** (500k chars/mes gratis) y `MediaService` con Signed PUT / `302` V4 Signed GET via `IAMCredentials:signBlob`.
- **Servidor FastMCP (`/mcp/sse`)**: 7 herramientas (`list_sites_status`, `get_site_blueprint`, `query_site_rag`, `get_run_trace`, `trigger_site_sync`, `plan_site`, `create_site`) protegidas con `TransportSecuritySettings` y `awb-mcp-client-sa` + auditoría en **Telegram**.

---

## Estructura de Módulos

- `app/core/`: Configuración (`pydantic-settings`), excepciones saneadas, reintentos `tenacity`, logging JSON correlacionado y seguridad OIDC/IP.
- `app/schemas/`: Contratos estrictos **Pydantic v2** (`extra="forbid"`) que alimentan `backend/openapi.json` (**62 rutas, 71 operaciones, 176 esquemas**).
- `app/gateways/`: `DecisionGateway`, `GenerativeGateway` y `DualInferenceGateway`.
- `app/services/`: `HarnessService`, `SiteService`, `PlannerService`, `SecretVaultService`, `PasskeyService`, `GuardrailService`, `IngestionService`, `MediaService`, `StyleService`, `TranslationService`, `TelemetryService`, `WebContextService`, etc.
- `app/api/v1/`: Endpoints REST tipados (`/health`, `/gateways/*`, `/admin/*`, `/sites/*`).
- `app/mcp/`: Servidor `FastMCP` sobre SSE montado en `/mcp`.
- `scripts/`: `export_openapi.py` (contrato OpenAPI 3.1.0) y `generate_dart_models.py` (paridad 1:1 con Flutter Web).

---

## Comandos Locales (`uv`)

```bash
cd backend
uv sync --all-extras
uv run uvicorn app.main:app --reload --port 8080
uv run python scripts/export_openapi.py
uv run python scripts/generate_dart_models.py
uv run ruff check .
uv run bandit -r app -ll
uv run pytest -q
```

> [!NOTE]
> En Windows, ejecuta `pytest` fuera del sandbox (`BypassSandbox: true` según [`AGENTS.md`](../AGENTS.md) §2) para evitar bloqueos en `socketpair` de `asyncio`/`anyio`.
