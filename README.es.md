<div align="center">

# AI Web & Portfolio Engine (`gcp-agentic-web-builder`)

**Estudio web agéntico multi-tenant y runtime de inferencia dual autoalojado, diseñado para operar a $0.00/mes en la Capa Gratuita de GCP y Cloudflare.**

🇬🇧 [Read in English](README.md) | 🇪🇸 **Español**

[![DevSecOps CI/CD](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml)
![Python 3.12](https://img.shields.io/badge/Python-3.12%20%2B%20uv-3776AB?logo=python&logoColor=white)
![FastAPI + FastMCP](https://img.shields.io/badge/FastAPI-OpenAPI%203.1%20%2B%20FastMCP-009688?logo=fastapi&logoColor=white)
![Astro + React](https://img.shields.io/badge/Astro%205-%2B%20React%2019%20Islands-BC52EE?logo=astro&logoColor=white)
![Flutter Web](https://img.shields.io/badge/Flutter%20Web-Admin%20SPA-02569B?logo=flutter&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-Keyless%20OIDC-844FBA?logo=terraform&logoColor=white)
![FinOps $0/mo](https://img.shields.io/badge/FinOps-%240.00%2Fmes-10B981)
![License: MIT](https://img.shields.io/badge/Licencia-MIT-blue.svg)

[Plataforma (`flm33p.com`)](https://flm33p.com) · [Demo Aislada (`builder.flm33p.com`)](https://builder.flm33p.com) · [Arquitectura](docs/ARCHITECTURE.md) · [Seguridad y Amenazas](docs/SECURITY_AND_THREAT_MODEL.md) · [FinOps $0/mes](docs/FINOPS_COST_ANALYSIS.md)

</div>

---

## ¿Qué Problema Resuelve?

Los generadores web con IA convencionales suelen arrastrar tres fallos de arquitectura:
1. **Un único LLM generativo para todo**: desperdician tokens de salida y añaden segundos de latencia en clasificaciones o rúbricas cerradas donde un **Modelo de Decisión "System 1"** responde en ~50–200 ms con **0 tokens de salida facturados**.
2. **HTML plano sin arquitectura de datos**: no distinguen qué secciones necesitan una colección filtrable en base de datos (0 tokens en visita), cuáles requieren búsqueda vectorial aislada (RAG) y qué activos multimedia deben entregarse vía CDN privado.
3. **Cuotas mezcladas y costes fijos ocultos**: exponen la cuota de administración al tráfico público o dependen de infraestructura de pago (`Cloud SQL`, `GCP External ALB`, `Serverless VPC Connectors`, contenedores pesados con Chromium/TeXLive).

**AI Web & Portfolio Engine** resuelve estos tres problemas mediante un **Estudio Unificado en 1 Paso (Flutter Web)**, un **Harness Agéntico nativo en Python por SSE de 7 pasos (FastAPI + `nh3`)**, un **Motor Web Multisitio aislado (Astro SSR + Islas React)** e **Infraestructura Multi-Cloud 100 % Keyless (Terraform en GCP + Cloudflare)**.

---

## Visión General del Sistema (`$0.00/mes` Multi-Cloud)

![Arquitectura Multi-Cloud AI Web & Portfolio Engine](docs/diagrams/es/01-system-overview-cloud.svg)

> Desglose técnico y notas de ingeniería: [`docs/diagrams/DIAGRAMS_GUIDE.md`](docs/diagrams/DIAGRAMS_GUIDE.md) · Suite visual en español ([`docs/diagrams/es/`](docs/diagrams/es/)) e inglés ([`docs/diagrams/`](docs/diagrams/))


---

## Los 5 Pilares de Ingeniería

| Pilar | Qué se ha Construido | Cifras y Trade-offs Clave | Documentación |
| :--- | :--- | :--- | :--- |
| **1. FinOps Multi-Cloud a `$0.00/mes`** | Cloud Run v2 (`min=0`, `cpu_idle=true`), Firestore DB+Vector en lugar de Cloud SQL (`-$15/mes`), Cloudflare Worker LB + `caches.default` + `stale-if-error` en lugar de GCP ALB (`-$18/mes`), Direct VPC Egress (`-$15/mes`) y motor PDF `moderncv` en cliente (`-$15/mes`). | **\$75–110/mes → \$0.00/mes**; presupuesto `$2` con alerta temprana `0.1` vía Pub/Sub → Telegram; sync cada 6h `ETag`/`SHA-256` (`-83%` cold starts). | [Análisis FinOps](docs/FINOPS_COST_ANALYSIS.md) |
| **2. Inferencia Dual y Aislamiento de Planos** | Separación estricta entre **Plano de Control** (`studio.flm33p.com`) y **Plano de Datos** (`*.flm33p.com`). Cuatro motores en runtime: Catálogo BD 0-tokens, System 1 (`gemini-decision-1` / Cloudflare `Clef` / Ollama `/v1/systemone` / `Jev`), Pool System 2 de hasta 3 modelos (round-robin + failover + caché compartida) + RAG por `section_id`, y PDF `moderncv` en navegador. | **0 tokens de salida** en System 1 (`noul`/`choice`/`score`); rate limit global `120 rpm` + límite por web; caché LRU/TTL `SHA-256`. | [Guía de Arquitectura](docs/ARCHITECTURE.md) |
| **3. Harness Agéntico Nativo (v3/v4)** | Pipeline SSE acotado de 7 pasos (`1800s` Cloud Run + relevo automático `HANDOFF`), registro modular `SkillRegistry` (4 skills bajo demanda), marcado delimitado 1-shot (`<!-- AWB_BLOCK -->`), saneo Rust `nh3`, validador determinista a 0 tokens + máx. 1 reparación, iteración quirúrgica (`<!-- AWB_PATCH -->`) y rollback de 10 versiones. | **9 temas WCAG AA** (`minimal`..`showcase`) + importador `DESIGN.md` + **18 efectos React Bits** (`/preview/fx`) + **12 fuentes `.woff2` autoalojadas** + Cloud Translation v3 (500k chars/mes gratis). | [Guía de Arquitectura](docs/ARCHITECTURE.md) |
| **4. Seguridad Zero-Bearer y Guardarraíles** | `awb-backend` cerrado (`roles/run.invoker`, sin `allUsers`), Passkeys WebAuthn zero-config (`HKDF-SHA256` → `Ed25519`, cookie `__Host-awb_session`), bóveda `AES-256-GCM` en Firestore, **8 Service Accounts dedicadas** (0 claves JSON), `demo-isolated-vpc`, guardarraíles en 2 etapas `<allowed_task>` y `SafeWebContextService` anti-SSRF. | **0 claves IAM estáticas**; lectura cero en claro de secretos; cuenta `awb-mcp-client-sa` sin roles de proyecto restringida a `/mcp/sse`. | [Seguridad y Amenazas](docs/SECURITY_AND_THREAT_MODEL.md) |
| **5. DevSecOps, Chaos y Observabilidad** | CI paralelo (`Gitleaks`, `Ruff`, `Bandit`, `pip-audit`, `Pytest`, `Astro + Deno`, `Flutter`, `Trivy Docker+IaC`) + CD Keyless WIF OIDC fijado a `main`; 3 experimentos Chaos con Locust; telemetría cookieless HMAC + `Grafana Cloud Free Tier` + alertas SRE a Telegram. | **193+ tests backend**; generación determinista **1:1 OpenAPI 3.1 → Dart y TS** (**62 rutas, 71 operaciones, 176 esquemas**); 0 hallazgos en Bandit. | [Diagrama DevSecOps y Chaos](docs/diagrams/es/06-devsecops-ci-cd-and-chaos.svg) |

---

## Dogfooding Real (`flm33p.com`)

Ningún caso de uso está hardcodeado en la plataforma: el propio panel `studio.flm33p.com` se utiliza para planificar, generar y operar los sitios del portfolio:

| Sitio / Superficie              | Dominio / Ruta                                     | Motores de Runtime Utilizados                                                                        | Estado                      |
| :------------------------------ | :------------------------------------------------- | :--------------------------------------------------------------------------------------------------- | :-------------------------- |
| **Panel Admin Privado**         | `studio.flm33p.com` *(Cloudflare Zero Trust)*      | SPA Flutter Web + Proxy Node 22 OIDC + Passkeys WebAuthn + Consola SSE                               | **En Producción (Privado)** |
| **Panel Demo Aislado**          | [`builder.flm33p.com`](https://builder.flm33p.com) | VPC aislada `demo-isolated-vpc` (`0` roles IAM, `0` secretos, modo demo offline)                     | **En Producción**           |
| **1. Portfolio Profesional**    | [`flm33p.com`](https://flm33p.com) *(Raíz Apex)*   | Catálogo Firestore `projects` (0 tok) + RAG aislado + Adaptador de CV a PDF `moderncv` en navegador  | **En proceso**              |
| **2. Comparador de Portátiles** | `comparador.flm33p.com` *(Subdominio)*             | Motor de Decisión (`gemini-decision-1` / `Clef` / Ollama) con rúbricas `component`/`alert`/`verdict` | **En proceso**              |




> [!TIP]
> El paquete completo de textos, fichas de catálogo, guardarraíles `<allowed_task>` y rúbricas System 1 listo para subir a `studio.` y generar tanto la web showcase del proyecto como tu portfolio está en [`docs/archive/PORTFOLIO_SITE_PACK.md`](docs/archive/PORTFOLIO_SITE_PACK.md).

---

## Estructura del Monorepo

```text
gcp-agentic-web-builder/
├── backend/         # Python 3.12 + uv + FastAPI + FastMCP (/mcp/sse) + Harness SSE + Dual Gateways
├── web_engine/      # Astro 5 SSR + Islas React 19 + Tailwind + 18 React Bits + PDF moderncv en cliente
├── admin_panel/     # SPA Flutter Web (Obsidian Studio MVVM) + Proxy Node 22 OIDC/Passkey
├── infra/           # 7 módulos Terraform (Cloud Run v2, Firestore, GCS, IAM OIDC, Ops, Cloudflare)
├── chaos/           # Suite Locust aislada (Pico HTTP 429, Apagón Ollama, Fallo 500 -> Telegram)
├── docs/            # Guías de arquitectura, despliegue, seguridad y FinOps (junto a diagrams/ y archive/)
├── scripts/         # Generador de diagramas SVG, scripts backup Firestore->GCS, puente Stdio OIDC MCP
└── .github/         # Pipeline DevSecOps CI/CD Keyless (Gitleaks, Bandit, pip-audit, Trivy, WIF OIDC)
```

| Módulo | README | Stack |
| :--- | :--- | :--- |
| **Backend & Servidor MCP** | [`backend/README.md`](backend/README.md) | Python 3.12, `uv`, FastAPI, Pydantic v2, `google-genai`, `nh3`, `pypdf`, FastMCP |
| **Motor Web Público** | [`web_engine/README.md`](web_engine/README.md) | Astro 5 SSR, React 19, Tailwind CSS, tests Deno, renderizador `moderncv` PDF en navegador |
| **Panel de Control Admin** | [`admin_panel/README.md`](admin_panel/README.md) | Flutter Web (MVVM), Proxy Node 22 OIDC/WebAuthn, modelos Dart 1:1 desde OpenAPI |
| **Infraestructura como Código** | [`infra/README.md`](infra/README.md) | Terraform >= 1.8, 7 módulos modulares GCP + Cloudflare, Worker `hybrid_lb.js` |
| **Chaos Engineering** | [`chaos/README.md`](chaos/README.md) | Locust (ejecutor determinista `inprocess` y modo HTTP `live`) |

---

## Arranque Rápido Local (Docker Compose)

1. **Copiar la plantilla de variables de entorno**:
   ```bash
   cp .env.example .env
   ```
   *(Configura `SECRET_VAULT_KEY`, `GCP_PROJECT_ID` y opcionalmente Ollama local o Telegram. Nunca subas `.env` a Git.)*

2. **Levantar el backend FastAPI y el emulador oficial de Firestore**:
   ```bash
   docker compose up --build
   ```
   - API REST y Swagger OpenAPI: `http://localhost:8080/docs`
   - Salud y estado de Circuit Breakers: `http://localhost:8080/health`
   - Servidor FastMCP SSE: `http://localhost:8080/mcp/sse`

3. **Ejecutar tests y linters del backend (`uv`)**:
   ```bash
   cd backend
   uv sync --all-extras
   uv run ruff check .
   uv run bandit -r app -ll
   uv run pytest -q
   ```
   *(En Windows, ejecuta `pytest` fuera del sandbox según [`AGENTS.md`](AGENTS.md) §2 para evitar bloqueos en el `socketpair` de `asyncio`/`anyio`.)*

4. **Regenerar y verificar los diagramas SVG de arquitectura**:
   ```bash
   python scripts/generate_diagrams.py --verify
   ```

---

## Despliegue Completo en Producción (`$0.00/mes` · GCP + Cloudflare)

La guía paso a paso con todos los comandos, variables y salidas de Terraform está documentada en **[`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md)**. Resumen del flujo keyless en 4 etapas:

1. **Bootstrap Keyless en GCP**: crea el bucket GCS versionado para `tfstate` remoto y una Service Account `terraform-deployer` usada mediante *Impersonation* IAM (0 claves JSON).
2. **Terraform Fase 1 (Base GCP, `enable_cloudflare = false`)**: inyecta `awb-secret-vault-key` por `stdin` en Secret Manager y despliega las 8 Service Accounts + WIF OIDC, Firestore + índices vectoriales, GCS privado, Artifact Registry, los 4 servicios Cloud Run v2 placeholder, Cloud Scheduler y presupuesto.
3. **CI/CD Keyless (GitHub Actions WIF OIDC)**: configura las variables `GCP_PROJECT_ID`, `GCP_REGION`, `PROJECT_PREFIX`, `GCP_WORKLOAD_IDENTITY_PROVIDER` y `GCP_CD_SERVICE_ACCOUNT`, y ejecuta `.github/workflows/ci-cd.yml` (`push` a `main` o `workflow_dispatch` con `deploy_to_gcp = true`) para construir y desplegar las imágenes reales.
4. **Terraform Fase 2 (Cloudflare Edge + Grafana)**: activa `enable_cloudflare = true` con `CLOUDFLARE_API_TOKEN` para levantar DNS wildcard, Worker LB (`stale-if-error` 24 h) y Zero Trust Access en `studio.`, y conecta **Grafana Cloud Free Tier** con `awb-grafana-ro-sa`.

---

## Índice de Documentación

* **[Referencia de Arquitectura (v4 / ADR-063)](docs/ARCHITECTURE.md)** — Documento técnico vigente con los diagramas SVG de arquitectura integrados.
* **[Guía de Despliegue Completo (`DEPLOYMENT.md`)](docs/DEPLOYMENT.md)** — Runbook completo paso a paso (Bootstrap GCP Keyless, Terraform Fase 1 y 2, CI/CD WIF, Cloudflare Zero Trust, Grafana Cloud Free Tier y puente MCP local).
* **[Guía Técnica de Diagramas (`DIAGRAMS_GUIDE.md`)](docs/diagrams/DIAGRAMS_GUIDE.md)** — Resumen visual y notas detalladas de ingeniería para las 6 láminas (EN + ES).
* **[Arquitectura de Seguridad y Modelo de Amenazas](docs/SECURITY_AND_THREAT_MODEL.md)** — Matriz STRIDE, mínimo privilegio de las 8 Service Accounts, Passkeys WebAuthn, Bóveda y Guardarraíles IA.
* **[Análisis FinOps (`$0.00/mes`)](docs/FINOPS_COST_ANALYSIS.md)** — Comparativa detallada frente a arquitecturas cloud estándar (`$75–110/mes`).
* **[Índice Temático de Decisiones (ADR-001 a ADR-063)](docs/ADR_INDEX.md)** — Resumen ejecutivo para entrevistas de System Design.
* **[Bitácora Viva de Progreso](docs/PROGRESS.md)** · **[Archivo (`PRD_MASTER`, `HARNESS_ARCHITECTURE`, `PORTFOLIO_SITE_PACK`)](docs/archive/)** · **[Política de Seguridad](SECURITY.md)** · **[Reglas Agénticas (`AGENTS.md`)](AGENTS.md)**

---

## Licencia

Publicado bajo [Licencia MIT](LICENSE). Los datos personales, claves y configuraciones privadas de sitios quedan siempre fuera del control de versiones.
