# Backend API & Agent Engine (`/backend`)

Servicio central en **Python 3.12** gestionado con **`uv`** y construido sobre **FastAPI** + **Pydantic v2**.

## Responsabilidades
- **Agente Planeador y Constructor (`/plan` & `/build`)**: Genera y valida `SiteBlueprint`, `InferenceBinding` y `SiteSpec`.
- **Gateway de Inferencia Dual**:
  - *Plano de Control (Admin)*: Modelos de alta capacidad (Gemini Pro, Claude, Ollama local, BYOK).
  - *Plano de Datos (Visitantes)*:
    - Modelos de decisión "System 1" (`Gemini Decisions API` con `gemini-decision-1` en `google-genai` `v1beta` — preguntas `noul`, `choice`, `score` con 0 tokens de salida —, `Clef` en Cloudflare Workers AI, `Jev` y fallback calibrado).
    - Modelos generativos "System 2" (`Gemini Flash` con `google-genai` y flag `USE_VERTEX_AI`, `Ollama` local, `BYOK`), y consultas directas a **Firestore** (0 tokens).
- **Ingesta y Detección Serverless**: Extracción vía GitHub API, PDFs y `markdown.new` con control `ETag` + `SHA-256`.
- **Subida Multimedia**: Generación de **Signed URLs** contra Google Cloud Storage.
- **Servidor MCP**: Implementado con **FastMCP** sobre SSE en `/mcp/sse` con autenticación Bearer y auditoría vía **Telegram**.

## Estructura de Módulos (Fase 1A)
- `app/core/`: Configuración (`pydantic-settings`), excepciones de dominio y seguridad Bearer/Rate-Limit.
- `app/schemas/`: Contratos estrictos **Pydantic v2** (`SiteBlueprint`, `InferenceBinding`, `SiteSpec` y esquemas API).
- `app/gateways/`: `DecisionGateway` (System 1), `GenerativeGateway` (System 2) y `DualInferenceGateway` (aislamiento de planos, caché `SHA-256` y circuit-breaker).
- `app/api/v1/`: Endpoints REST tipados para salud, gateways, control plane (`/admin/sites/*`) y data plane (`/sites/*`).
- `scripts/export_openapi.py`: Exporta el contrato congelado `openapi.json` (OpenAPI 3.1.0).

## Comandos Locales (`uv`)
```bash
uv sync --all-extras
uv run uvicorn app.main:app --reload --port 8080
uv run python scripts/export_openapi.py
uv run pytest tests -v
uv run ruff check .
```
