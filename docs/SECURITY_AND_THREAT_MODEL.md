# Arquitectura de Seguridad y Modelo de Amenazas (`SECURITY_AND_THREAT_MODEL.md`)

> [!IMPORTANT]
> La plataforma aplica un enfoque de **Defensa en Profundidad Zero-Bearer, Mínimo Privilegio y Fail-Closed**: ningún servicio público almacena secretos de administración, ninguna Service Account usa claves JSON estáticas y ningún endpoint del backend admite `allUsers`.

![Arquitectura de Seguridad Zero-Bearer y Fronteras de Confianza](diagrams/es/04-zero-bearer-security-threat-model.svg)

> Notas técnicas del diagrama: [`DIAGRAMS_GUIDE.md §4`](diagrams/DIAGRAMS_GUIDE.md#4-seguridad-zero-bearer-y-modelo-de-amenazas)

---

## 1. Fronteras de Confianza y Superficies Expuestas

| Superficie | Host / Ruta | Quién Accede | Mecanismo de Autenticación / Aislamiento |
| :--- | :--- | :--- | :--- |
| **Control Plane Admin** | `studio.flm33p.com` | Solo Administrador | Cloudflare Zero Trust Access (`Cf-Access-Jwt-Assertion` RS256) + Google OIDC / WebAuthn Passkey (`__Host-awb_session`) + Proxy Node 22 same-origin con OIDC `roles/run.invoker`. |
| **Demo Aislada** | `builder.flm33p.com` | Público | `awb-demo-panel` con `0` secretos, `0` roles IAM, conectado a `demo-isolated-vpc` con regla de firewall egress `deny 0.0.0.0/0` vía Direct VPC Egress. |
| **Data Plane Público** | `flm33p.com` / `*.flm33p.com` | Visitantes y Bots | Cloudflare Worker (`hybrid_lb.js`) → `awb-web-engine` SSR → rutas proxy `/api/sites/*` autenticadas hacia `awb-backend` con OIDC (`awb-web-engine-sa`). |
| **Servidor MCP** | `/mcp/sse` en `awb-backend` | Clientes MCP Admin | Impersonation sobre `awb-mcp-client-sa` (`0` roles de proyecto), `TransportSecuritySettings` anti-DNS-rebinding, rechazado con `HTTP 401` en `/api/v1/admin/*`. |
| **Scheduler & Alertas** | `/admin/sync/dispatch`, `/admin/ops/monitoring-alert` | GCP Cloud Scheduler / Pub/Sub | Tokens Google OIDC RS256 validados contra JWKS (`iss`, `aud`, `exp`, `email` exacto de `awb-scheduler-sa`). |

---

## 2. Matriz de Mínimo Privilegio IAM (8 Service Accounts, 0 Claves JSON)

Definida declarativamente en [`infra/modules/gcp_iam_oidc/main.tf`](../infra/modules/gcp_iam_oidc/main.tf):

| Service Account | Rol / Alcance Exacto | Para Qué Sirve y Restricción Clave |
| :--- | :--- | :--- |
| `awb-backend-sa` | `roles/datastore.user`, `roles/logging.logWriter`, `roles/monitoring.metricWriter`, `roles/cloudtranslate.user`, `roles/secretmanager.secretAccessor` (solo sobre `secret-vault-key`), `roles/iam.serviceAccountTokenCreator` (sobre sí misma para `signBlob`), `roles/storage.objectUser` en el bucket privado (y `roles/aiplatform.user` opcional si `use_vertex_ai=true`). | Ejecuta FastAPI/FastMCP y firma URLs GCS V4 **sin claves JSON privadas** usando IAM Credentials `signBlob`. |
| `awb-web-engine-sa` | `roles/run.invoker` sobre `awb-backend` (0 acceso directo a Firestore, GCS o Secret Manager). | Permite a las rutas SSR de Astro invocar únicamente el Data Plane del backend. |
| `awb-admin-panel-sa` | `roles/run.invoker` sobre `awb-backend`. | Permite al proxy Node 22 de `studio.` invocar el backend tras validar al usuario administrador. |
| `awb-demo-panel-sa` | **0 roles IAM en el proyecto** (`roles = []`). | Identidad inerte del servicio `builder.` dentro de `demo-isolated-vpc`. |
| `awb-scheduler-sa` | `roles/run.invoker` sobre `awb-backend`. | Ejecuta el cron cada 6h y los push OIDC de Pub/Sub hacia alertas Telegram. |
| `awb-mcp-client-sa` | **0 roles de proyecto**; `roles/run.invoker` sobre `awb-backend`; impersonable solo por `mcp_impersonator_emails`. | Identidad dedicada para clientes MCP externos; `verify_control_plane_oidc_token(allow_mcp_client=True)` la acepta solo en `/mcp/` y la bloquea (`401`) en cualquier ruta REST Admin. |
| `awb-github-cd-sa` | `roles/run.developer`, `roles/artifactregistry.writer`, `roles/iam.serviceAccountUser` sobre las 4 SAs de runtime. | Despliegue CI/CD vía **Workload Identity Federation (OIDC)** restringido estrictamente a `assertion.ref == 'refs/heads/main'`. |
| `awb-grafana-ro-sa` | `roles/monitoring.viewer`, `roles/logging.viewer`. | Cuenta de solo lectura para conectar Grafana Cloud Free Tier sin permisos de escritura ni acceso a datos de negocio. |

---

## 3. Controles Criptográficos y de Identidad

### 3.1 Login Admin Dual: Google OIDC + Passkeys WebAuthn Zero-Config
Implementado en [`backend/app/services/passkey_service.py`](../backend/app/services/passkey_service.py) y [`admin_panel/proxy/passkey.mjs`](../admin_panel/proxy/passkey.mjs):
* **Sin configuración manual**: `PasskeyService` deriva un par de claves **Ed25519** determinista mediante `HKDF-SHA256` a partir de `SECRET_VAULT_KEY` + `GCP_PROJECT_ID` (sin variables nuevas ni redespliegues).
* **Validación WebAuthn estricta**: `rpId` y `origin` fijados desde `PUBLIC_BASE_DOMAIN` (`studio.<dominio>`, sin confiar en cabeceras `Host` en producción); verificación CBOR acotada en bytes y profundidad (`_MAX_CBOR_BYTES = 65536`, `_MAX_CBOR_DEPTH = 8`) soportando `ES256` (P-256), `RS256` (`>=2048` bits) y `EdDSA` (`Ed25519`); exige flags `UP + UV + AT` y detecta regresiones de `signCount`.
* **Consumo atómico anti-replay**: los retos (`_admin_passkey_challenges`, TTL `120 s`) se consumen atómicamente vía `FirestoreRepository.consume_document`.
* **Sesión en Proxy Node 22**: verifica JWTs `EdDSA` contra el JWKS público y `active_credential_hashes` (caché 30 s invalidada al registrar/revocar), emite cookie **`__Host-awb_session`** (`HttpOnly; SameSite=Strict; Secure` en HTTPS), revoca `jti` en logout y exige la cabecera personalizada `X-Requested-With: awb-studio` frente a CSRF en mutaciones con cookie, además de *rate-limiting* (`20 req/min/IP`) y tope de payload (`64 KiB`).

### 3.2 Bóveda de Secretos (`SecretVaultService` — AES-256-GCM)
Implementado en [`backend/app/services/secret_vault_service.py`](../backend/app/services/secret_vault_service.py):
* Cifrado autenticado **AES-256-GCM** por secreto/conexión con clave maestra derivada mediante `PBKDF2-HMAC-SHA256` (`120.000` iteraciones), *nonce* aleatorio de 96 bits y `secret_key` como AAD.
* Almacenamiento único en Firestore (`_admin_vault` y `_admin_connections`) con `expire_at` automático y **borrado físico `DELETE`** (sin *tombstones*).
* **Lectura cero en texto plano**: ni la API REST ni FastMCP devuelven claves ni vistas enmascaradas (`masked_value` fue eliminado); únicamente exponen un hash `hmac-sha256:` para auditoría visual.
* Hidratación bajo demanda en *cold start* con caché TTL de `60 s`.

### 3.3 Arranque Fail-Closed en Producción
`Settings.validate_production_secrets` impide el arranque de `awb-backend` en producción (`ENVIRONMENT=production` o presencia de `K_SERVICE` en Cloud Run) si `SECRET_VAULT_KEY` conserva valores de ejemplo o tiene menos de 16 caracteres, y `GoogleOidcTokenVerifier` falla cerrado si `BACKEND_OIDC_AUDIENCE` queda vacía.

---

## 4. Modelo de Amenazas STRIDE y Controles en Runtime

| Categoría STRIDE | Amenaza Concreta | Mitigación Implementada y Verificada |
| :--- | :--- | :--- |
| **Spoofing (Suplantación)** | Falsificación de IP visitante para evadir el Rate Limiter (`X-Forwarded-For` / `CF-Connecting-IP`), o suplantación del origen Cloudflare. | `extract_client_ip` valida `X-AWB-Origin-Verify` en tiempo constante (`hmac.compare_digest`) antes de confiar en `CF-Connecting-IP` y toma el salto más a la derecha añadido por Cloud Run en `X-Forwarded-For`. |
| **Tampering (Manipulación / XSS)** | Inyección de `<script>`, event handlers inline, `<iframe>` maliciosos o robo de cookies en bloques HTML/CSS generados por IA o Sandbox. | Saneo estricto HTML5 mediante **Rust `nh3`** (`html_sanitizer.py`), CSS prefijado con `[data-awb-block="..."]`, bloqueo de `allow-same-origin` junto a `allow-scripts` en `SandboxIframeBlock` y saneo anti-DOM escape (`document.cookie`, `window.top`). |
| **Repudiation (Repudio)** | Acciones administrativas o llamadas MCP externas sin trazabilidad. | Auditoría obligatoria en **Telegram** para cada tool MCP, publicación/fallo de harness y alertas SRE; logs estructurados JSON en Cloud Logging correlacionados por `X-Cloud-Trace-Context`. |
| **Information Disclosure (Fuga de Datos)** | Filtración de tokens/URLs en errores `500`, secretos en salida del LLM, o acceso público a PDFs privados en GCS. | `_format_httpx_error` sanea respuestas upstream (detalle completo solo en logs de servidor); errores `500` devuelven mensaje genérico + `request_id` sin `Access-Control-Allow-Origin: *`; `scrub_output()` limpia patrones `AIza`/`sk-`/`ghp_`/`Bearer`; el bucket GCS tiene `public_access_prevention = "enforced"` y `UBLA` (lectura solo por IAM OAuth2 o `302` Signed GET temporal). |
| **Denial of Service (DoS)** | Saturación de tokens/cuotas IA por tráfico público, *path traversal* en proxy, o cuelgues de streaming SSE. | Límite global Data Plane (`120 rpm`) + límite por sitio + caché LRU/TTL `SHA-256`; exclusión de `client_ip`/`rate_limit_per_min_override` del body en `/gateways/*`; `AbortController` limpio en proxy Node 22; timeouts escalonados Worker (`95 s`) → Backend (`85 s`) → Web Engine (`120 s`); `stale-if-error` 24 h en Cloudflare Edge. |
| **Elevation of Privilege (Escalada)** | **Prompt Injection** para exfiltrar prompts del sistema, forzar criterios de evaluación desde el cliente, o **SSRF** hacia metadatos GCP (`169.254.169.254`). | **1)** `DataPlaneGuardrailService` (`guardrail_service.py`): criba regex a 0 tokens + clasificador System 1 `<allowed_task>` (`fail_open`/`fail_closed`) + delimitadores XML `<rag_context>`/`<visitor_input>`; **2)** Eliminado `decision_questions` de `VisitorAIActionRequest` (rúbricas cargadas solo desde servidor); **3)** `SafeWebContextService` (`web_context_service.py`) fuerza HTTPS público, bloquea DNS privado/loopback/CGNAT/metadatos y revalida redirecciones con tope de `256 KB`. |

---

## 5. Cadena de Seguridad DevSecOps en CI/CD

Configurada en [`.github/workflows/ci-cd.yml`](../.github/workflows/ci-cd.yml):
1. **`Gitleaks`**: escaneo completo del historial Git para impedir fugas de secretos.
2. **`Ruff` + `Bandit`**: linting estático y SAST Python (`0` hallazgos requeridos).
3. **`pip-audit`**: auditoría de CVEs sobre el lockfile de producción exportado (`uv export --frozen --no-dev`), ejecutado de forma aislada sin engordar la imagen runtime.
4. **`Trivy` (Contenedores + IaC)**: escaneo de los `Dockerfiles` no-root (`backend`, `web_engine`, `admin_panel`) y de todos los módulos `.tf` de `/infra` (con una única excepción documentada en `.trivyignore` para `AVD-GCP-0066` — cifrado estándar de Google en GCS a `$0/mes` frente a KMS CMEK de pago).
5. **Despliegue OIDC sin secretos**: GitHub Actions intercambia su JWT OIDC por credenciales temporales de `awb-github-cd-sa` únicamente desde `refs/heads/main`.
