# Infrastructure as Code (`/infra`)

Módulos declarativos en **Terraform** para el aprovisionamiento con coste **$0/mes (Free Tier)** en **Google Cloud Platform (GCP)** y **Cloudflare**.

## Recursos Gestionados
- **Google Cloud Run**: Servicio contenedorizado con `min_instance_count = 0`, `max_instance_count = 2` y `cpu_throttling = true`.
- **Google Cloud Firestore**: Base de datos NoSQL en modo Native con índices vectoriales nativos.
- **Google Cloud Storage**: Buckets con políticas CORS y ciclo de vida para multimedia y exportaciones.
- **Secret Manager & IAM**: Gestión segura de credenciales e identidad federada (Workload Identity Federation / OIDC para GitHub Actions).
- **Cloud Scheduler & Cloud Monitoring**: Tareas programadas de sincronización (`ETag`/`SHA-256`) y alertas conectadas a Telegram.
- **Cloudflare**: Configuración de DNS, CDN y Workers AI (`Clef`).
