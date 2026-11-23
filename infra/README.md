# Infrastructure as Code (`/infra`)

Módulos declarativos en **Terraform** (>= 1.8) para desplegar **AI Web & Portfolio Engine** con coste **$0.00/mes (Always Free Tier)** en **Google Cloud Platform (`us-central1`)** y **Cloudflare**, aplicando arquitectura **100% Keyless** (Workload Identity Federation OIDC + IAM `signBlob` + Impersonation).

---

## Arquitectura Modular

| Módulo | Responsabilidad | Guardarraíles `$0/mes` y Seguridad |
| :--- | :--- | :--- |
| [`gcp_iam_oidc`](modules/gcp_iam_oidc/main.tf) | 6 Service Accounts dedicadas + **Workload Identity Pool (OIDC)** para GitHub Actions | **0 claves JSON** (`google_service_account_key`); `sa-backend` usa `roles/iam.serviceAccountTokenCreator` sobre sí misma para `signBlob` y `sa-demo-panel` tiene **0 roles IAM** |
| [`gcp_storage`](modules/gcp_storage/main.tf) | Bucket GCS privado para multimedia y exportaciones | `US-CENTRAL1`, `uniform_bucket_level_access = true`, `public_access_prevention = "enforced"`, CORS `PUT` estricto y reglas `lifecycle_rule` (< 5 GB Always Free) |
| [`gcp_firestore`](modules/gcp_firestore/main.tf) | Base de datos `(default)` `FIRESTORE_NATIVE` + índice vectorial | Búsqueda vectorial nativa en `rag_chunks` (dimensión 768) sin Cloud SQL (~$15/mes ahorrados) |
| [`gcp_secrets_registry`](modules/gcp_secrets_registry/main.tf) | Artifact Registry Docker + Secret Manager (`mcp-admin-token`, `secret-vault-key`) | Retención de últimas 3 imágenes (< 0.5 GB Always Free); secretos sin valores en texto plano en Terraform |
| [`gcp_cloud_run`](modules/gcp_cloud_run/main.tf) | **4 servicios Cloud Run v2**: `backend`, `web-engine`, `admin-panel` (URL #1 privada) y `demo-admin-panel` (URL #2 aislada) | `min_instance_count = 0`, `cpu_idle = true`; `demo-admin-panel` corre con **Direct VPC Egress** en `demo-isolated-vpc` sin conector Serverless de pago y sin secretos |
| [`gcp_ops`](modules/gcp_ops/main.tf) | Pub/Sub, Cloud Scheduler diario (ETag/SHA-256), alerta HTTP 500 y Billing Budget condicional | Máx. 3 jobs gratuitos/mes; métricas basadas en logs hacia webhook de Telegram |
| [`cloudflare_edge`](modules/cloudflare_edge/main.tf) | Cloudflare Pages (espejo portfolio) + **Worker Load Balancer ($0/mes)** + DNS wildcard (`*`) + Zero Trust Access | Activable con `enable_cloudflare = true`; protege `studio.<dominio>` con Zero Trust Access gratuito, aísla el demo en `builder.<dominio>` y enruta dinámicamente `*.<dominio>` |

### Defensa "Cloud Council": ¿Por qué Cloudflare Worker Load Balancer para `portfolio`?
* **GCP External Application Load Balancer**: ~$18/mes fijos por la regla de reenvío (*forwarding rule*) incluso con 0 visitas.
* **Cloudflare Load Balancing (add-on)**: ~$5/mes fijos.
* **Cloudflare Worker LB ([`hybrid_lb.js`](modules/cloudflare_edge/worker/hybrid_lb.js))**: **$0.00/mes perpetuos** (100.000 peticiones/día gratis), reparto por peso configurable (`portfolio_gcp_weight`) entre **GCP Cloud Run** y **Cloudflare Pages**, *failover* automático (< 3.5 s o `HTTP >= 500`) y cabeceras de trazabilidad (`X-Served-By`, `X-LB-Strategy`, `X-Failover-Triggered`).

---

## Flujo de Arranque Seguro (Bootstrap -> GCP -> Cloudflare)

1. **Preparar credenciales ADC con Impersonation y bucket remoto `tfstate`** (ver [`docs/GCP_SECURE_ONBOARDING_GUIDE.pdf`](../docs/GCP_SECURE_ONBOARDING_GUIDE.pdf)).
2. **Copiar plantillas locales (ignoradas por Git)**:
   ```powershell
   Copy-Item infra/backend.hcl.example infra/backend.hcl
   Copy-Item infra/terraform.tfvars.example infra/terraform.tfvars
   ```
3. **Inicializar Terraform**:
   ```powershell
   cd infra
   terraform init -backend-config=backend.hcl
   ```
4. **Crear contenedores de Secret Manager e inyectar sus versiones sin tocar disco ni `tfstate`**:
   ```powershell
   terraform apply -target=google_project_service.enabled -target=module.gcp_secrets_registry
   # Luego añade los valores por stdin con gcloud secrets versions add:
   # "tu-token-seguro" | gcloud secrets versions add awb-mcp-admin-token --data-file=- --project=TU_PROJECT_ID
   # "tu-clave-aes-32bytes" | gcloud secrets versions add awb-secret-vault-key --data-file=- --project=TU_PROJECT_ID
   ```
5. **Desplegar Fase 1 (solo GCP, `enable_cloudflare = false`) y luego Fase 2 (Cloudflare Edge, `enable_cloudflare = true` + variable de entorno `CLOUDFLARE_API_TOKEN`)**:
   ```powershell
   terraform validate
   terraform plan
   terraform apply
   ```
