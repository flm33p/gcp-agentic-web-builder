# Backend API & Agent Engine (`/backend`)

Servicio central en **Python 3.12** gestionado con **`uv`** y construido sobre **FastAPI** + **Pydantic v2**.

## Responsabilidades
- **Agente Planeador y Constructor (`/plan` & `/build`)**: Genera y valida `SiteBlueprint`, `InferenceBinding` y `SiteSpec`.
- **Gateway de Inferencia Dual**:
  - *Plano de Control (Admin)*: Modelos de alta capacidad (Gemini Pro, Claude, Ollama local, BYOK).
  - *Plano de Datos (Visitantes)*: Modelos de decisión "System 1" (`Clef` en Workers AI / `Jev`), modelos generativos "System 2" (`Gemini Flash` con `google-genai` y flag `USE_VERTEX_AI`), y consultas directas a **Firestore** (0 tokens).
- **Ingesta y Detección Serverless**: Extracción vía GitHub API, PDFs y `markdown.new` con control `ETag` + `SHA-256`.
- **Subida Multimedia**: Generación de **Signed URLs** contra Google Cloud Storage.
- **Servidor MCP**: Implementado con **FastMCP** sobre SSE en `/mcp/sse` con autenticación Bearer y auditoría vía **Telegram**.
