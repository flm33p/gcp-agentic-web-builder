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
│   │   └── admin_api_client.dart       # Cliente HTTP tipado REST + SSE Harness + Signed URLs
│   └── repositories/
│       └── admin_repository.dart       # Fuente única de verdad (Live FastAPI + Demo Offline)
├── domain/
│   └── use_cases/plan_and_build_use_case.dart  # Plantillas PRD y utilidades de secciones
└── ui/
    ├── core/                           # Design Tokens Preview + importador DESIGN.md + widgets compartidos
    └── features/
        ├── auth/                       # Login Admin (Bearer Token / Modo Demo)
        ├── project_wizard/             # Vista 1: Estudio Unificado 1-paso (4 Bloques) + Consola SSE
        ├── plan_designer/              # Vista 2: Biblioteca de Borradores, Trazas y Planes
        ├── sites/                      # Vista 3: Sitios Web, Historial de Versiones y Rollback
        ├── monitoring/                 # Vista 4: Cuotas aisladas, Circuit Breakers y Chaos 500
        └── configuration/              # Vista 5: Bóveda AES-256-GCM y Conexiones nombradas
```

## 3. Vistas Principales
- **Crear Proyecto (Estudio Unificado en 1 paso)**: 4 bloques continuos en una sola vista (`Identidad/Subdominio bloqueable + Instrucciones Generales + Refs`, `8 Presets visuales + Importador DESIGN.md 0 tokens + Idiomas ES/EN`, `Conexiones nombradas + Rate Limit + Presupuestos`, y `0..N Secciones Especiales repetibles` [Catálogo manual/IA, Evaluador System 1 con Score Global, RAG aislado con Guardrail de tarea, Fuentes Sincronizables]). Barra inferior con `Guardar Borrador` (0 tokens), `Aplicar Config sin IA` (0 tokens) y `Generar y Publicar con IA` con consola SSE en vivo y checkpoints reanudables.
- **Revisar Planes**: Biblioteca de borradores, ejecuciones fallidas/interrumpidas/canceladas y planes guardados en Firestore con apertura directa en Tab 0, reanudación desde paso N, visor de trazas, duplicación y borrado.
- **Mis Sitios Web**: Gestión operativa (`Editar en Estudio` hacia Tab 0, historial de hasta 10 versiones con rollback 0 tokens, portfolio raíz, modo mantenimiento, Sync `ETag`/`SHA-256` y exportación `.zip`).

## 4. Verificación y Build Web
```bash
cd admin_panel
flutter pub get
flutter analyze
flutter test
flutter build web --release
```
