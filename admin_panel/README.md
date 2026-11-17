# Admin Control Panel (`/admin_panel`)

Aplicación SPA privada desarrollada en **Flutter Web** (`flutter build web`) bajo arquitectura **MVVM (Model-View-ViewModel)** + capa de Repositorios para la administración integral del **AI Web & Portfolio Engine** en el Plano de Control.

## 1. Paridad 1:1 con FastAPI (`OpenAPI 3.1.0`)
Los modelos de dominio y contratos API en `lib/data/models/openapi_models.dart` mantienen paridad estricta 1:1 con `backend/openapi.json` (enumerados, valores por defecto, `DateTime` UTC ISO-8601, `fromJson`/`toJson`/`copyWith` y `validateModelAndEffort`).

Para regenerar los modelos tras cambios en los esquemas Pydantic v2 del backend:
```bash
# Desde la raíz del repositorio (Python 3.12 + uv)
python backend/scripts/generate_dart_models.py

# O desde /admin_panel (Dart SDK)
dart run tool/generate_openapi_models.dart
```

## 2. Arquitectura MVVM y Capas
```text
lib/
├── data/
│   ├── models/openapi_models.dart      # Contratos tipados 1:1 desde backend/openapi.json
│   ├── services/
│   │   ├── auth_service.dart           # Sesión OAuth JWT / Firebase Auth + Bearer Token
│   │   └── admin_api_client.dart       # Cliente HTTP tipado REST + PUT directo a GCS Signed URLs
│   └── repositories/
│       └── admin_repository.dart       # Fuente única de verdad (Live FastAPI + Demo Offline)
├── domain/
│   └── use_cases/plan_and_build_use_case.dart  # Plantillas 4 sitios PRD y edición de SiteBlueprint
└── ui/
    ├── core/                           # Tema Styles Refero y widgets compartidos
    └── features/
        ├── auth/                       # Login Admin (OAuth JWT / Bearer Token / Modo Demo)
        ├── project_wizard/             # Vista 1: Asistente de proyectos, fuentes y Signed URLs
        ├── plan_designer/              # Vista 2: Mesa de Diseño interactiva /plan
        └── monitoring/                 # Vista 3: Cuotas aisladas, Circuit Breakers, Sync, ZIP y Chaos 500
```

## 3. Vistas Principales
- **Asistente de Proyectos**: Carga rápida de las 4 plantillas genéricas del PRD (Portfolio + CV RAG, Landing Repo GitHub, Comparador System 1 y Radar Noticias IA), gestión de fuentes (`github_repo`, `pdf_document`, `markdown_url`, `raw_text`, `media_asset`) y subida directa de multimedia/PDFs a Cloud Storage mediante *Signed URLs V4* (`POST /api/v1/admin/media/signed-url` + `PUT` directo al bucket).
- **Mesa de Diseño `/plan`**: Permite revisar el `SiteBlueprint` propuesto, cambiar el tema (*Styles Refero*: `minimal`, `terminal`, `bento`, `brutalist`), ajustar estrategias de almacenamiento (`firestore_collection`, `firestore_vector_rag`, `static_cdn`), cambiar el motor por widget (`DATABASE_ONLY`, `DECISION_MODEL`, `GENERATIVE_RAG`, `SCHEDULED_EXTRACTOR`), seleccionar proveedor (`gemini_decisions`, `cloudflare_clef`, `jev_api`, `gemini_ai_studio`, `vertex_ai`, `ollama_local`, `byok_openai_compatible`), `ModelTier` (`low`/`mid`/`high`) y `ReasoningEffort` (`minimal`/`low`/`medium`/`high`/`xhigh` validado según modelo), y pulsar **"Aprobar Plan y Publicar Web"**.
- **Dashboard Operativo**: Compara en tiempo real las cuotas del **Plano de Control** frente al **Plano de Datos**, muestra el estado de *Circuit Breakers*, permite disparar sincronización `ETag`/`SHA-256`, inspeccionar `SiteSpec` JSON, descargar el `.zip` exportable y probar alertas a Telegram vía Chaos HTTP 500.

## 4. Verificación y Build Web
```bash
cd admin_panel
flutter pub get
flutter analyze
flutter test
flutter build web --release
```
