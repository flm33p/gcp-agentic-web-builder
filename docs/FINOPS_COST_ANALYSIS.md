# Análisis FinOps: Arquitectura de Producción a `$0.00/mes` (`FINOPS_COST_ANALYSIS.md`)

> [!TIP]
> El objetivo de coste **$0.00/mes perpetuo** no es un truco de prototipo ni requiere sacrificar disponibilidad, seguridad ni observabilidad: se alcanza mediante **sustituciones arquitectónicas explícitas** diseñadas para permanecer cómodamente dentro de los límites *Always Free* de GCP y Cloudflare.

![Comparativa FinOps: Stack Convencional vs AWB $0/mes](diagrams/es/05-finops-0-dollar-architecture.svg)

> Notas técnicas del diagrama: [`DIAGRAMS_GUIDE.md §5`](diagrams/DIAGRAMS_GUIDE.md#5-arquitectura-finops-0mes)

---

## 1. Comparativa de Costes: Stack Convencional vs. AWB

| Capa / Capacidad | Stack Cloud Convencional | Coste Estándar | Sustitución en AWB | Coste AWB | Ahorro |
| :--- | :--- | :---: | :--- | :---: | :---: |
| **Base de Datos + Vectores** | Cloud SQL PostgreSQL + `pgvector` (no escala a 0 en GCP) + Pinecone | ~\$15–25/mes | **Firestore Native + Vector Search** (`find_nearest`, `1 GiB` y `50k` lecturas/día Always Free) | **\$0.00** | ~\$15–25/mes |
| **Load Balancer + TLS + Routing** | GCP External HTTP(S) ALB (regla de reenvío fija 24/7) + Cloud Armor | ~\$18–25/mes | **Cloudflare Worker LB (`hybrid_lb.js`)** + Edge Cache (`100k req/día` gratis) | **\$0.00** | ~\$18–25/mes |
| **Aislamiento de Red VPC** | Serverless VPC Access Connector (2 VMs `e2-micro` fijas 24/7) | ~\$15/mes | **Direct VPC Egress** nativo de Cloud Run v2 para `awb-demo-panel` (`flow_sampling=0.1`) | **\$0.00** | ~\$15/mes |
| **Render PDF / LaTeX / Scraping** | Contenedor Cloud Run pesado (`2–4 GiB RAM`) con TeXLive + Playwright/Chromium | ~\$10–25/mes | **Renderer `moderncv` 100 % en navegador (`latex-wasm.ts`)** + `markdown.new` + `pypdf` en backend `<512 MiB` | **\$0.00** | ~\$10–25/mes |
| **Cómputo API y Frontend SSR** | Instancias mínimas calientes (`min=1`) o cluster GKE | ~\$20–40/mes | **4 Cloud Run v2** con `min_instance_count=0`, `cpu_idle=true` y `concurrency=80` (2M req/mes gratis) | **\$0.00** | ~\$20–40/mes |
| **Inferencia IA en Runtime** | LLM generativo grande para cada filtro, evaluación o traducción | Variable (alto) | **Catálogo BD (0 tok)** + **System 1 (0 output tok)** + **Cloud Translation v3 (500k/mes gratis)** + caché `SHA-256` | **\$0.00** | ~\$5–20/mes |
| **Observabilidad y Alertas** | Stack ELK / Prometheus autoalojado 24/7 | ~\$15+/mes | **Grafana Cloud Free Tier** (10k series / 50 GB logs) + logs JSON + Firestore TTL 30d | **\$0.00** | ~\$15+/mes |
| **TOTAL ESTIMADO** | — | **~\$75–110+/mes** | — | **\$0.00/mes** | **100 %** |

---

## 2. Guardarraíles Implementados en Código y Terraform

Mantener el coste en **$0.00** bajo tráfico real exige evitar fugas silenciosas de cuotas (lecturas repetidas en Firestore, invocaciones redundantes a Cloud Run, acumulación de artefactos Docker o bots inflando escrituras):

### 2.1 Edge Caching y Reducción de Cold Starts
* **Cloudflare `caches.default` (`hybrid_lb.js`)**: cachea en el borde las respuestas `GET`/`HEAD` públicas normalizando `Accept-Language` (`es`/`en`), evitando invocar `awb-web-engine` ni `awb-backend` en visitas repetidas.
* **Respaldo `stale-if-error` (24 h)**: si `awb-web-engine` sufriese un pico o timeout transitorio, el Worker sirve la copia cacheada (`X-AWB-Edge-Cache: STALE`) en lugar de provocar reintentos en cascada.
* **Paralelización SSR + `Cache-Control`**: `web_engine` paraleliza colecciones con `Promise.all` y emite `public, max-age=60, s-maxage=300, stale-while-revalidate=120` junto a `Vary: Accept-Language`.
* **Scheduler cada 6 horas (`0 */6 * * *`)**: alineado con `SyncInterval.EVERY_6H` en lugar de un cron cada hora, reduciendo un **83 %** los *cold starts* programados y manteniendo el trabajo dentro de los **3 jobs gratuitos/mes** de Cloud Scheduler.

### 2.2 Protección de Cuotas en Firestore, GCS y Artifact Registry
* **Caché de hidratación en memoria (TTL `60 s`)**: evita que cada petición consecutiva vuelva a leer `sites` y la bóveda en Firestore (`SiteService` y `SecretVaultService`).
* **Caché de Signed GET V4 (`45 min`)**: `MediaService` cachea en LRU/TTL las URLs firmadas para imágenes y vídeos embebidos, ahorrando llamadas repetidas a la API `IAMCredentials:signBlob`.
* **Supresión de escrituras innecesarias**:
  - Las cargas embebidas de imágenes y vídeos (`<img>`/`<video>`) no escriben registros `DOWNLOAD` en Firestore (se reservan para descargas reales `.pdf` o `?download=1`).
  - Los pageviews de bots detectados por `User-Agent` se filtran antes de escribir en `_telemetry_events` / `_telemetry_daily`.
* **TTLs automáticos (`google_firestore_field`)**: expiración automática a 30 días en `_admin_runs`, `_admin_vault`, `_admin_connections`, `_admin_passkey_challenges`, `_telemetry_events` y `_telemetry_daily` para permanecer por debajo de `1 GiB` gratuito.
* **Ciclo de vida en Cloud Storage (`< 5 GB` Always Free)**: borrado a `7 días` de borradores bajo `drafts/`, expiración a `30 días` de `firestore-backups/`, `AbortIncompleteMultipartUpload` a `1 día` y límite de versiones no actuales (`7 días` / `1` versión).
* **Limpieza en Artifact Registry (`< 0.5 GB` Always Free)**: purga automática de imágenes sin etiqueta (`> 1 h`) y etiquetadas antiguas (`> 24 h`), conservando únicamente las **2 versiones más recientes** por imagen (`keep_count = 2`).

### 2.3 Presupuesto de Seguridad y Alerta Temprana
* `infra/modules/gcp_ops/main.tf` aprovisiona un **GCP Billing Budget** con umbral por defecto de **`$2.00/mes`** y una regla temprana al **10 % (`$0.20` de gasto real)** más previsión **`FORECASTED_SPEND` al 100 %**, conectada vía Pub/Sub al bot de **Telegram** para actuar mucho antes de que aparezca un cargo inesperado.
* En el **Harness Agéntico**, `HarnessBudgetLimits` limita por ejecución el total de tokens, tokens de salida por llamada, reparaciones y duración acumulada entre tramos `HANDOFF`.
