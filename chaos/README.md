# Chaos Engineering & Load Testing (`/chaos`)

Suite de pruebas de estrés, resiliencia e inyección de fallos implementada con **Locust** y aislada de las dependencias de producción de `/backend` (`AGENTS.md`).

## 1. Instalación Aislada (Nunca en `/backend`)

Crea un entorno aislado para ejecutar Locust sin engordar la imagen runtime de Cloud Run:

```bash
python -m venv .venv-chaos
# Linux / macOS: source .venv-chaos/bin/activate
# Windows PowerShell: .\.venv-chaos\Scripts\Activate.ps1
pip install -r chaos/requirements.txt
```

## 2. Los 3 Experimentos Soportados (`docs/archive/PRD_MASTER.md`)

1. **Experimento 1 — Aislamiento de Planos y Corte `HTTP 429`**:
   Ráfaga de peticiones sobre `POST /api/v1/sites/{site_id}/ai-action` (`Experiment1DataPlaneFloodUser`) comprobando cómo el *Rate Limiter* del Plano de Datos corta el abuso con `HTTP 429`, mientras `GET /api/v1/admin/sites` (`Experiment1ControlPlaneAdminUser`) mantiene disponibilidad `200 OK` y latencia normal en el Plano de Control.
2. **Experimento 2 — Apagón de IA Local (`Ollama`) y Circuit Breaker**:
   Simula fallos consecutivos del endpoint local (`Experiment2LocalAiBlackoutUser`) hasta alcanzar `DECISION_CIRCUIT_BREAKER_THRESHOLD=3`, validando la apertura del circuito en `/health` y el failover automático a `calibrated_fallback` con `output_tokens=0` y **0 errores HTTP 5xx** hacia el visitante.
3. **Experimento 3 — Inyección de Fallo Crítico `500` y Alerta en Telegram**:
   Llamada autenticada a `POST /api/v1/admin/chaos/trigger-500` (`Experiment3TelegramChaos500User`) verificando el `HTTP 500` controlado (`chaos_fault_injected`), la captura en Cloud Monitoring y el envío de notificación a **Telegram**.

## 3. Ejecución Reproducible de los 3 Experimentos

### Modo determinista en memoria (sin red ni servidores externos)
```bash
python chaos/run_experiments.py --mode inprocess
```

### Modo en vivo contra `docker-compose.yml` o Cloud Run
```bash
export ADMIN_OIDC_TOKEN="$(gcloud auth print-identity-token)" # Opcional en local dev
python chaos/run_experiments.py --mode live --base-url http://localhost:8080 --admin-token "$ADMIN_OIDC_TOKEN"
```

## 4. Ejecución con Locust (Web UI y Headless)

### Interfaz Web Interactiva (`http://localhost:8089`)
```bash
export ADMIN_OIDC_TOKEN="$(gcloud auth print-identity-token)"
locust -f chaos/locustfile.py --host http://localhost:8080
```

### Modo Headless (CI / Staging / Cloud Run)
```bash
export ADMIN_OIDC_TOKEN="$(gcloud auth print-identity-token)"
locust -f chaos/locustfile.py \
  --host https://awb-backend-xxxx.a.run.app \
  --headless \
  -u 100 \
  -r 20 \
  --run-time 30s \
  --only-summary
```

Variables opcionales:
* `CHAOS_TARGET_HOST` (por defecto `http://localhost:8080`)
* `CHAOS_SITE_ID` (por defecto `laptop-comparator`)
* `ADMIN_OIDC_TOKEN` (Google OIDC ID Token para entornos protegidos por Cloud Run IAM)
* `CHAOS_ENABLE_EXP3_500` (`true`/`false`, activa o desactiva el disparo de fallo 500 en `Experiment3TelegramChaos500User`)
