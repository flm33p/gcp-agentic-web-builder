# Guía de Despliegue Completo en Producción (`$0.00/mes` · GCP + Cloudflare)

> [!IMPORTANT]
> Esta guía cubre el ciclo completo desde **cero hasta producción** aplicando arquitectura **100 % Keyless** (sin claves JSON estáticas de Service Accounts, sin tokens compartibles de administrador y manteniéndose dentro de las capas *Always Free* de Google Cloud Platform y Cloudflare).

---

## Prerrequisitos

* **Cuenta GCP** con facturación habilitada *(necesaria para habilitar APIs aunque el consumo objetivo sea `$0.00/mes`)*.
* **Dominio propio gestionado en Cloudflare** (plan gratuito).
* **Repositorio en GitHub** (fork o copia de `gcp-agentic-web-builder`) con GitHub Actions habilitado.
* **Herramientas locales**:
  * Google Cloud SDK (`gcloud`)
  * Terraform `>= 1.8`
  * Python `3.12` + `uv` *(solo si ejecutas el puente MCP local o pruebas en máquina)*

---

## Vista General del Despliegue (4 Etapas)

1. **Bootstrap Keyless en GCP**: bucket `tfstate` remoto + Service Account `terraform-deployer` con *Impersonation*.
2. **Terraform Fase 1 (`enable_cloudflare = false`)**: secretos, IAM/WIF, Firestore, GCS, Artifact Registry y 4 servicios Cloud Run v2 placeholder.
3. **CI/CD Keyless en GitHub Actions**: compilación y despliegue de imágenes reales (`backend`, `web-engine`, `admin-panel`, `demo-admin-panel`).
4. **Terraform Fase 2 (`enable_cloudflare = true`) + Observabilidad**: DNS wildcard, Worker LB (`stale-if-error` 24 h), Zero Trust Access y Grafana Cloud Free Tier.

---

## Paso 1 · Bootstrap Keyless de GCP (`tfstate` + Impersonation)

Evita descargar claves JSON (`GOOGLE_APPLICATION_CREDENTIALS`). Todo se autentica mediante impersonation temporal sobre `terraform-deployer`:

```powershell
# 1. Variables base (sustituye con tus valores reales)
$PROJECT_ID = "tu-gcp-project-id"
$USER_EMAIL = "tu-usuario@gmail.com"
$REGION     = "us-central1"

gcloud config set project $PROJECT_ID

# 2. Bucket remoto para el estado de Terraform (tfstate) con versionado
gcloud storage buckets create "gs://$PROJECT_ID-tfstate" `
  --location=$REGION `
  --uniform-bucket-level-access
gcloud storage buckets update "gs://$PROJECT_ID-tfstate" --versioning

# 3. Service Account dedicada para Terraform + permisos de impersonation
gcloud iam service-accounts create terraform-deployer `
  --display-name="Terraform Keyless Deployer"

gcloud projects add-iam-policy-binding $PROJECT_ID `
  --member="serviceAccount:terraform-deployer@$PROJECT_ID.iam.gserviceaccount.com" `
  --role="roles/owner"

gcloud iam service-accounts add-iam-policy-binding `
  "terraform-deployer@$PROJECT_ID.iam.gserviceaccount.com" `
  --member="user:$USER_EMAIL" `
  --role="roles/iam.serviceAccountTokenCreator"

# 4. Iniciar ADC impersonando la SA (sin claves JSON en disco)
gcloud auth application-default login `
  --impersonate-service-account="terraform-deployer@$PROJECT_ID.iam.gserviceaccount.com"
```

Prepara ahora los archivos locales de Terraform (ambos están ignorados por Git):

```powershell
Copy-Item infra/backend.hcl.example infra/backend.hcl
Copy-Item infra/terraform.tfvars.example infra/terraform.tfvars
```

Edita `infra/backend.hcl` con tu bucket `<project_id>-tfstate` y completa los campos iniciales en `infra/terraform.tfvars` manteniendo `enable_cloudflare = false`.

---

## Paso 2 · Secret Manager sin Tocar Disco ni `tfstate`

Para evitar que la clave maestra de la bóveda (`AES-256-GCM`) quede escrita en archivos o en el estado de Terraform:

```powershell
cd infra
terraform init -backend-config=backend.hcl

# Habilita las APIs necesarias y crea el repositorio Artifact Registry + recurso secreto vacío
terraform apply -target=google_project_service.enabled -target=module.gcp_secrets_registry

# Inyecta la clave aleatoria de 32 bytes directamente por stdin
$VAULT_KEY = -join ((48..57 + 65..90 + 97..122) | Get-Random -Count 32 | ForEach-Object { [char]$_ })
$VAULT_KEY | gcloud secrets versions add awb-secret-vault-key --data-file=- --project=$PROJECT_ID
```

---

## Paso 3 · Terraform Fase 1 (Solo GCP · `enable_cloudflare = false`)

Despliega la base GCP completa utilizando las imágenes placeholder (`hello`) definidas por defecto en `terraform.tfvars.example`:

```powershell
terraform validate
terraform plan
terraform apply
```

Este paso aprovisiona:
* **8 Service Accounts dedicadas** y el **Workload Identity Pool + Provider OIDC** fijado a `refs/heads/main`.
* **Firestore Native `(default)`** con protección contra borrado, TTL automático (`expire_at`) y los 2 índices vectoriales de `rag_chunks`.
* **Cloud Storage privado** (`UBLA` + bloqueo total de acceso público) con lifecycle automático (`drafts/` a 7 días, `firestore-backups/` a 30 días).
* **Artifact Registry** con retención máxima de **2 imágenes** (`keep_count = 2`).
* **4 servicios Cloud Run v2** (`min_instance_count = 0`, `cpu_idle = true`): `awb-backend`, `awb-web-engine`, `awb-admin-panel` y `awb-demo-panel` (este último sobre `demo-isolated-vpc` con Direct VPC Egress y denegación total de egress).
* **Cloud Scheduler** horario/cada 6h, **Pub/Sub + DLQ**, **Uptime Check** `/healthz` y **Billing Budget** (si `enable_billing_budget = true`).

Guarda las salidas que necesitarás en GitHub Actions:

```powershell
terraform output -raw github_oidc_workload_identity_provider
terraform output -raw github_cd_service_account_email
```

---

## Paso 4 · CI/CD Keyless en GitHub Actions (Primer Despliegue Real)

En tu repositorio de GitHub, ve a **Settings → Secrets and variables → Actions → Variables** y crea las siguientes variables *(no hace falta ningún Secret estático)*:

| Variable | Valor |
|---|---|
| `GCP_PROJECT_ID` | Tu `<PROJECT_ID>` de GCP |
| `GCP_REGION` | `us-central1` |
| `PROJECT_PREFIX` | `awb` *(o el `project_prefix` elegido en `terraform.tfvars`)* |
| `GCP_WORKLOAD_IDENTITY_PROVIDER` | Valor de `terraform output -raw github_oidc_workload_identity_provider` |
| `GCP_CD_SERVICE_ACCOUNT` | Valor de `terraform output -raw github_cd_service_account_email` |

Ejecuta el pipeline [`.github/workflows/ci-cd.yml`](../.github/workflows/ci-cd.yml):
* En cada `push` a `main`, o manualmente mediante **Actions → DevSecOps CI/CD Pipeline → Run workflow** marcando **`deploy_to_gcp = true`**.
* El workflow pasa **Gitleaks**, **Ruff**, **Bandit**, **pip-audit**, **Pytest**, **Astro + Deno**, **Flutter** y **Trivy** (Dockerfiles + Terraform); tras aprobar todas las puertas, autentica por **OIDC** y publica las imágenes reales en:
  * `<prefix>-backend`
  * `<prefix>-web-engine`
  * `<prefix>-admin-panel` y `<prefix>-demo-admin-panel`

---

## Paso 5 · Terraform Fase 2 (Cloudflare Edge + Zero Trust Access)

Una vez desplegadas las imágenes reales en Cloud Run, conecta tu dominio en Cloudflare:

1. Genera un **Cloudflare API Token** con permisos sobre Zone DNS, Workers Scripts/Routes y Zero Trust Access (y opcionalmente un secreto aleatorio para `origin_verify_secret`).
2. Actualiza `infra/terraform.tfvars`:
   ```hcl
   enable_cloudflare               = true
   cloudflare_account_id           = "tu-account-id"
   cloudflare_zone_id              = "tu-zone-id"
   cloudflare_domain               = "tudominio.com"
   cloudflare_admin_allowed_emails = ["tu-email@gmail.com"]
   google_oauth_client_id          = "xxx.apps.googleusercontent.com"
   cf_access_aud                   = "tu-audience-zero-trust"
   cf_access_team_domain           = "https://tu-equipo.cloudflareaccess.com"
   origin_verify_secret            = "secreto-aleatorio-largo"
   ```
3. Aplica Terraform pasando el token por variable de entorno (sin escribirlo en disco):
   ```powershell
   $env:CLOUDFLARE_API_TOKEN = "tu-cloudflare-api-token"
   cd infra
   terraform plan
   terraform apply
   ```

Esto configura automáticamente:
* Registros DNS CNAME proxied: `@`, `www`, `studio`, `builder` y `*` (wildcard multi-tenant).
* **Worker Load Balancer (`hybrid_lb.js`)** con `caches.default` segmentado por idioma `ES`/`EN`, respaldo `stale-if-error` (24 h) e inyección de `X-AWB-Origin-Verify`.
* Política **Cloudflare Zero Trust Access** protegiendo `studio.<tudominio>`.

---

## Paso 6 · Verificación Post-Despliegue y Primer Acceso

1. **Verificar Backend Privado (con OIDC IAM)**:
   ```powershell
   $BACKEND_URL = terraform -chdir=infra output -raw backend_cloud_run_url
   $ID_TOKEN = gcloud auth print-identity-token --audiences="$BACKEND_URL"
   Invoke-RestMethod -Uri "$BACKEND_URL/health" -Headers @{ Authorization = "Bearer $ID_TOKEN" }
   ```
2. **Comprobar Demo Pública**: abre `https://builder.<tudominio>` y verifica que carga en modo `demo_isolated` sin secretos ni acceso a Firestore.
3. **Primer acceso al Estudio Admin**: entra en `https://studio.<tudominio>`, supera Cloudflare Zero Trust, inicia sesión con Google OIDC y registra tu **Passkey WebAuthn (Ed25519)**.
4. **Configurar IA y Alertas**: en la pestaña **Configuración**, añade tus conexiones nombradas (System 1 + Pool System 2 hasta 3 modelos) y, si lo deseas, configura tus tokens de **Telegram** para alertas operativas.

---

## Paso 7 · Observabilidad Híbrida `$0/mes` (Grafana Cloud Free Tier + Monitor)

### Arquitectura en 3 capas (`$0.00/mes`)
1. **Emisión (Backend FastAPI en Cloud Run)**:
   * Emite logs estructurados en JSON por `stdout` (`backend/app/core/telemetry_logging.py`) con correlación automática de trazas (`X-Cloud-Trace-Context` → `logging.googleapis.com/trace`).
   * Dual-write ligero en **Firestore** (`_telemetry_events` y `_telemetry_daily`, TTL automático a 30 días) para la pestaña **Monitor** de Flutter Web.
   * Sin almacenar IPs en claro: usa un hash diario rotatorio (`HMAC-SHA256`) + país (`CF-IPCountry`).
2. **Métricas y Alertas SRE (GCP Cloud Monitoring + Terraform)**:
   * `infra/modules/gcp_ops/main.tf` crea 5 *Log-based Metrics* (`ai_actions_count`, `downloads_count`, `guardrail_blocks_count`, `rate_limit_429_count`, `ai_action_latency_ms`), alertas SRE (`5xx`, `429`, latencia IA p95) enviadas vía Pub/Sub a **Telegram** (con DLQ y opción de Cloud Function desacoplada `awb-telegram-alerts`), y un Dashboard nativo en Cloud Monitoring.
3. **Visualización (Grafana Cloud Free Tier + Monitor Flutter)**:
   * Grafana Cloud (capa gratuita: 10k series métricas, 50 GB logs) lee directamente desde GCP Cloud Monitoring y Cloud Logging sin levantar servidores ni instancias GKE 24/7.

### Conectar Grafana Cloud Free Tier a GCP en 5 pasos
1. Verifica con `terraform output -raw grafana_reader_service_account_email` que existe la Service Account de solo lectura `<prefix>-grafana-ro-sa` (roles `roles/monitoring.viewer` y `roles/logging.viewer`).
2. Crea una cuenta gratuita en **Grafana Cloud** (`grafana.com`).
3. En Grafana Cloud → **Connections → Data sources**, añade:
   * **Google Cloud Monitoring**
   * **Google Cloud Logging**
4. Autentica el data source usando tu `<prefix>-grafana-ro-sa` *(evita subir credenciales a Git; si tu plan soporta Service Account Impersonation/Workload Identity úsalo prioritariamente, o rota periódicamente la credencial temporal)*.
5. Ve a **Dashboards → New → Import** e importa el fichero versionado:
   * [`infra/observability/grafana_dashboard.json`](../infra/observability/grafana_dashboard.json)

### Conectar los enlaces rápidos en Flutter `Monitor`
1. Abre tu panel Admin (`studio.<tudominio>`) → **Configuración → 6. Privacidad, Aviso Legal y Observabilidad**.
2. Pega la URL de tu dashboard en Grafana Cloud y la URL de **GCP Logs Explorer** (ej. filtrada por `resource.type="cloud_run_revision"`).
3. Guarda y abre la pestaña **Monitor**: aparecerán botones directos en la cabecera y podrás activar/desactivar alertas de Telegram para descargas, guardrails o uso de IA.

---

## Paso 8 · Conexión MCP Local Opcional (`awb-mcp-client-sa`)

Para conectar tu IDE o cliente MCP contra el endpoint privado `/mcp/` sin usar tokens estáticos ni abrir `allUsers`:

1. Otorga acceso solo sobre `/mcp/` añadiendo tu usuario o grupo en `mcp_invoker_members` dentro de `infra/terraform.tfvars` y aplica Terraform.
2. Usa el puente incluido [`scripts/mcp_cloud_run_bridge.py`](../scripts/mcp_cloud_run_bridge.py), que obtiene tokens OIDC frescos vía `gcloud` usando `awb-mcp-client-sa` (0 roles de proyecto; las rutas administrativas `/api/v1/admin/*` devuelven `HTTP 401` si se intentan invocar con esa cuenta):
   ```powershell
   $env:AWB_MCP_URL = "$(terraform -chdir=infra output -raw backend_cloud_run_url)/mcp/"
   python scripts/mcp_cloud_run_bridge.py
   ```
