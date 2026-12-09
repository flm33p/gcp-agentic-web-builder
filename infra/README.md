# Infrastructure as Code (`/infra`)

Módulos declarativos en **Terraform** (>= 1.8) para desplegar **AI Web & Portfolio Engine** con coste **$0.00/mes (Always Free Tier)** en **Google Cloud Platform (`us-central1`)** y **Cloudflare**, aplicando arquitectura **100 % Keyless** (Workload Identity Federation OIDC + IAM `signBlob` + Impersonation).

---

## Arquitectura Modular

| Módulo | Responsabilidad | Guardarraíles `$0/mes` y Seguridad |
| :--- | :--- | :--- |
| [`gcp_iam_oidc`](modules/gcp_iam_oidc/main.tf) | **8 Service Accounts dedicadas** + **Workload Identity Pool (OIDC)** para GitHub Actions | **0 claves JSON**; `awb-backend-sa` usa `signBlob` sobre sí misma; `awb-demo-panel-sa` tiene **0 roles IAM**; `awb-mcp-client-sa` tiene **0 roles de proyecto** (solo `/mcp/`); `awb-grafana-ro-sa` solo lectura; WIF fijado a `refs/heads/main`. |
| [`gcp_storage`](modules/gcp_storage/main.tf) | Bucket GCS privado para multimedia, borradores y backups | `US-CENTRAL1`, `uniform_bucket_level_access = true`, `public_access_prevention = "enforced"`, CORS `PUT` estricto y reglas `lifecycle_rule` (`drafts/` 7d, `firestore-backups/` 30d, `< 5 GB` Always Free). |
| [`gcp_firestore`](modules/gcp_firestore/main.tf) | Base de datos `(default)` `FIRESTORE_NATIVE` + 2 índices vectoriales + TTL | `DELETE_PROTECTION_ENABLED`, TTL `expire_at` en 6 colecciones internas/telemetría, índices vectoriales `rag_chunks` (con y sin `section_id`) sin Cloud SQL (`-$15/mes`). |
| [`gcp_secrets_registry`](modules/gcp_secrets_registry/main.tf) | Artifact Registry Docker + Secret Manager (`secret-vault-key`) | Retención de últimas **2** imágenes y purga a 24 h (`< 0.5 GB` Always Free); secretos sin valores en texto plano en Terraform ni `tfstate`. |
| [`gcp_cloud_run`](modules/gcp_cloud_run/main.tf) | **4 servicios Cloud Run v2**: `awb-backend` (cerrado, sin `allUsers`, `1800s`), `awb-web-engine` (`max=3`, probe `/healthz`), `awb-admin-panel` (imagen única `studio.`) y `awb-demo-panel` (`builder.`) | `min_instance_count = 0`, `cpu_idle = true`, `deletion_protection = true`; `awb-demo-panel` corre con **Direct VPC Egress** en `demo-isolated-vpc` (`flow_sampling = 0.1`, denegación egress `0.0.0.0/0`) sin conector Serverless de pago. |
| [`gcp_ops`](modules/gcp_ops/main.tf) | Cloud Scheduler cada 6h (`ETag`/`SHA-256`), 5 *Log-based Metrics*, Uptime Check `/healthz`, Pub/Sub + DLQ, Cloud Function opcional `awb-telegram-alerts` y Billing Budget (`$2`, alerta `0.1`) | Máx. 3 jobs gratuitos/mes; notificaciones SRE y de presupuesto vía Pub/Sub OIDC Push (o Cloud Function opcional) hacia **Telegram**. |
| [`cloudflare_edge`](modules/cloudflare_edge/main.tf) | **Worker Load Balancer ($0/mes)** + Edge Cache `stale-if-error` + DNS (`@`, `www`, `studio`, `builder`, `*`) + Zero Trust Access | Activable con `enable_cloudflare = true`; protege `studio.<dominio>` con Zero Trust Access gratuito, inyecta `X-AWB-Origin-Verify`, cachea `GET`/`HEAD` públicos en `caches.default` (24 h fallback `STALE`) y enruta dinámicamente `*.<dominio>`. |

### Defensa "Cloud Council": ¿Por qué Cloudflare Worker Load Balancer?
* **GCP External Application Load Balancer**: ~\$18/mes fijos por la regla de reenvío (*forwarding rule*) incluso con 0 visitas.
* **Cloudflare Load Balancing (add-on)**: ~\$5/mes fijos.
* **Cloudflare Worker LB ([`hybrid_lb.js`](modules/cloudflare_edge/worker/hybrid_lb.js))**: **\$0.00/mes perpetuos** (100.000 peticiones/día gratis), enrutamiento directo hacia **GCP Cloud Run** (`studio.`, `builder.`, apex y wildcard `*.<dominio>`), caché edge normalizada por idioma + respaldo `stale-if-error` 24 h y validación de origen (`X-AWB-Origin-Verify`).

---

## Flujo de Arranque Seguro (Bootstrap → GCP → Cloudflare)

> Consulta el runbook completo de extremo a extremo (incluyendo variables de GitHub Actions WIF, verificación OIDC, Grafana Cloud Free Tier y puente MCP) en [`docs/DEPLOYMENT.md`](../docs/DEPLOYMENT.md).

1. **Preparar credenciales ADC con Impersonation y bucket remoto `tfstate`** (consulta [`docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md) y [`docs/SECURITY_AND_THREAT_MODEL.md`](../docs/SECURITY_AND_THREAT_MODEL.md)).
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
4. **Crear el contenedor de Secret Manager e inyectar la clave maestra sin tocar disco ni `tfstate`**:
   ```powershell
   terraform apply -target=google_project_service.enabled -target=module.gcp_secrets_registry
   # Añadir el valor por stdin con gcloud secrets versions add:
   # "tu-clave-aes-32bytes" | gcloud secrets versions add awb-secret-vault-key --data-file=- --project=TU_PROJECT_ID
   ```
5. **Desplegar Fase 1 (solo GCP, `enable_cloudflare = false`) y luego Fase 2 (Cloudflare Edge, `enable_cloudflare = true` + `CLOUDFLARE_API_TOKEN`)**:
   ```powershell
   terraform validate
   terraform plan
   terraform apply
   ```
