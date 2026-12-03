# Guía de Observabilidad Híbrida ($0/mes): GCP + Grafana Cloud Free Tier + Monitor

Esta guía explica cómo conectar **Grafana Cloud Free Tier** a tu proyecto de **GCP** usando el stack híbrido implementado en Terraform, manteniendo un coste permanente de **$0.00/mes**.

---

## 1. Arquitectura en 3 capas ($0/mes)
1. **Emisión (Backend FastAPI en Cloud Run)**:
   - Emite logs estructurados en JSON por `stdout` (`backend/app/core/telemetry_logging.py`) con correlación automática de trazas (`X-Cloud-Trace-Context` → `logging.googleapis.com/trace`).
   - Dual-write ligero en **Firestore** (`_telemetry_events` y `_telemetry_daily`, TTL automático a 30 días) para la pestaña **Monitor** de Flutter Web.
   - Sin almacenar IPs en claro: usa un hash diario rotatorio (`HMAC-SHA256`) + país (`CF-IPCountry`).
2. **Métricas y Alertas SRE (GCP Cloud Monitoring + Terraform)**:
   - `infra/modules/gcp_ops/main.tf` crea 5 *Log-based Metrics* (`ai_actions_count`, `downloads_count`, `guardrail_blocks_count`, `rate_limit_429_count`, `ai_action_latency_ms`), alertas SRE (`5xx`, `429`, latencia IA p95) enviadas vía Pub/Sub a **Telegram**, y un Dashboard nativo en Cloud Monitoring.
3. **Visualización (Grafana Cloud Free Tier + Monitor Flutter)**:
   - Grafana Cloud (capa gratuita: 10k series métricas, 50 GB logs) lee directamente desde GCP Cloud Monitoring y Cloud Logging sin levantar servidores ni instancias GKE 24/7.

---

## 2. Conectar Grafana Cloud Free Tier a GCP en 5 pasos
1. Aplica Terraform en `/infra` (`terraform apply`) para crear la Service Account de solo lectura `<prefix>-grafana-ro-sa` (roles `roles/monitoring.viewer` y `roles/logging.viewer`) y las métricas/dashboards.
2. Crea una cuenta gratuita en **Grafana Cloud** (`grafana.com`).
3. En Grafana Cloud → **Connections → Data sources**, añade:
   - **Google Cloud Monitoring**
   - **Google Cloud Logging**
4. Autentica el data source usando tu `<prefix>-grafana-ro-sa` (nota: evita subir credenciales JSON a Git; si generas una credencial temporal para Grafana Cloud, rótala periódicamente o usa Service Account Impersonation/Workload Identity si tu plan la soporta).
5. Ve a **Dashboards → New → Import** e importa el fichero versionado:
   - `infra/observability/grafana_dashboard.json`

---

## 3. Conectar los enlaces rápidos en Flutter `Monitor`
1. Abre tu panel Admin (`studio.<tudominio>`) → **Configuración → 6. Privacidad, Aviso Legal y Observabilidad**.
2. Pega la URL de tu dashboard en Grafana Cloud y la URL de **GCP Logs Explorer** (ej. filtrada por `resource.type="cloud_run_revision"`).
3. Guarda y abre la pestaña **Monitor**: aparecerán botones directos en la cabecera y podrás activar/desactivar alertas de Telegram para descargas, guardrails o uso de IA.
