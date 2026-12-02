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
│   │   ├── auth_service.dart           # Zero-Bearer Google OIDC (GIS) + Proxy same-origin + Modo Demo
│   │   └── admin_api_client.dart       # Cliente HTTP tipado REST + SSE Harness + Signed URLs + Estilos/Catálogo
│   └── repositories/
│       └── admin_repository.dart       # Fuente única de verdad (Live FastAPI + Demo Offline)
├── domain/
│   └── use_cases/plan_and_build_use_case.dart  # Plantillas PRD, catálogos, A/B y LaTeX CV
└── ui/
    ├── core/                           # 8 presets + Estilos WCAG AA (+ IA), DESIGN.md, CatalogEditorPanel
    └── features/
        ├── auth/                       # Login Admin (Google Identity OIDC en studio. / Demo en builder.)
        ├── project_wizard/             # Vista 1: Estudio Unificado 1-paso (4 Bloques) + Consola SSE
        ├── plan_designer/              # Vista 2: Biblioteca de Borradores, Trazas y Planes
        ├── sites/                      # Vista 3: Sitios Web, Rollback v1..v10 y Catálogo en vivo
        ├── monitoring/                 # Vista 4: Cuotas aisladas, Circuit Breakers y Chaos 500
        └── configuration/              # Vista 5: Bóveda AES-256-GCM y Conexiones nombradas
```

## 3. Vistas Principales y Proxy Node 22
- **Proxy Same-Origin (`admin_panel/proxy/server.mjs`)**: Sirve la SPA estática en Cloud Run e inyecta el Identity Token GCP (`aud = BACKEND_API_URL`) con soporte SSE sin buffering hacia el backend cerrado (`roles/run.invoker`), validando el ID Token de Google (`X-Admin-Id-Token`) del administrador.
- **Crear Proyecto (Estudio Unificado en 1 paso)**: 4 bloques continuos en una sola vista (`Identidad/Subdominio bloqueable + Instrucciones Generales expandibles + Refs`, `8 Presets visuales + + Nuevo Estilo WCAG AA (manual/IA) + Switch selector público + Importador DESIGN.md 0 tokens + Idiomas ES/EN`, `Conexiones nombradas + Rate Limit + Presupuestos`, y `0..N Secciones Especiales repetibles` [Catálogo manual/IA + editor de fichas/lotes, Evaluador System 1 con Score Global ponderado y Comparador A/B, RAG aislado con Guardrail `<allowed_task>` y Modo Documento LaTeX/CV, Fuentes Sincronizables]). Barra inferior con `Guardar Borrador` (0 tokens), `Aplicar Config sin IA` (0 tokens) y `Generar y Publicar con IA` con consola SSE en vivo y checkpoints reanudables.
- **Revisar Planes**: Biblioteca de borradores, ejecuciones fallidas/interrumpidas/canceladas y planes guardados en Firestore con apertura directa en Tab 0, reanudación desde paso N, visor de trazas, duplicación y borrado.
- **Mis Sitios Web**: Gestión operativa (`Editar en Estudio` hacia Tab 0, `Catálogo` en vivo, selector público de temas, historial de hasta 10 versiones con rollback 0 tokens, portfolio raíz, modo mantenimiento, Sync `ETag`/`SHA-256` y exportación `.zip`).

## 4. Verificación y Build Web
```bash
cd admin_panel
flutter pub get
flutter analyze
flutter test
flutter build web --release
```

## Login con passkey (opcional, 0 configuración manual)

1. Entra una vez con Google en `studio.`.
2. Ve a **Configuración → 5. Acceso con Passkeys** y pulsa **Añadir passkey**. La clave pública queda guardada en Firestore sin variables de entorno ni redespliegues.
3. En siguientes accesos aparecerá **Entrar con passkey** en la pantalla de login (Google sigue disponible como alternativa). Desde **Configuración** puedes revocar cualquier dispositivo al instante.
