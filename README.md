<div align="center">

# AI Web & Portfolio Engine (`gcp-agentic-web-builder`)

**He creado esta plataforma autoalojada para centralizar y operar mis propias webs con IA, mientras aprendo en profundidad GCP, Cloudflare, FastAPI, diseño de agentes, MCP y DevSecOps bajo la restricción real de operar a `$0.00/mes` en capa gratuita.**

🇪🇸 **Español** | 🇬🇧 [Read in English](README.en.md)

[![DevSecOps CI/CD](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml)
![Python 3.12](https://img.shields.io/badge/Python-3.12%20%2B%20uv-3776AB?logo=python&logoColor=white)
![FastAPI + FastMCP](https://img.shields.io/badge/FastAPI-OpenAPI%203.1%20%2B%20FastMCP-009688?logo=fastapi&logoColor=white)
![Astro + React](https://img.shields.io/badge/Astro%205-%2B%20React%2019%20Islands-BC52EE?logo=astro&logoColor=white)
![Flutter Web](https://img.shields.io/badge/Flutter%20Web-Admin%20SPA-02569B?logo=flutter&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-Keyless%20OIDC-844FBA?logo=terraform&logoColor=white)
![FinOps $0/mo](https://img.shields.io/badge/FinOps-%240.00%2Fmes-10B981)
![License: MIT](https://img.shields.io/badge/Licencia-MIT-blue.svg)

[Portfolio (`flm33p.com`)](https://flm33p.com) · [Showcase del Proyecto](https://gcp-agentic-web-builder.flm33p.com) · [Demo Aislada (`builder.flm33p.com`)](https://builder.flm33p.com) · [Arquitectura](docs/ARCHITECTURE.md) · [Seguridad y Amenazas](docs/SECURITY_AND_THREAT_MODEL.md) · [FinOps $0/mes](docs/FINOPS_COST_ANALYSIS.md)

</div>

---

## Por Qué Construí Esto

Empecé este proyecto con dos objetivos muy concretos:

1. **Una herramienta práctica para mi día a día**: quería un único panel privado (`studio.flm33p.com`) desde el que crear, iterar y operar mis propias webs (como mi portfolio o landing pages de proyectos) aprovechando la capa gratuita de una de las grandes nubes, pero manteniendo la flexibilidad de poder migrar fácilmente (por ello elegí Flutter para el panel de control, permitiendo llevarlo también a una app en mi PC o móvil).
2. **Un laboratorio real de aprendizaje en producción**: me sirve como laboratorio vivo para aprender a mantener una aplicación real en producción, mejorar continuamente su seguridad y monitorización e ir aplicando novedades de IA, profundizando en **GCP** (`Cloud Run v2`, `Firestore` + Vector Search, `GCS` Signed URLs, `IAM OIDC` sin claves), **Cloudflare** (`Workers`, `KV` global, `caches.default`, `Zero Trust`), **FastAPI + Pydantic v2**, **orquestación agéntica nativa en Python** (streaming SSE, saneo `nh3`, validación determinista), **FastMCP** y **DevSecOps / Chaos Engineering**.

Para mantener todo rápido y a coste cero, la arquitectura sigue una regla central: **aislar estrictamente el Panel de Administración (Control Plane) de las Webs Públicas (Data Plane)** y asignar a cada tarea el motor más ligero que la resuelva: colecciones de base de datos sin IA (`0` tokens) para catálogos, **modelos de decisión rápidos** (`0` tokens de salida) para evaluaciones estructuradas, un **pool de modelos generativos (LLMs)** + RAG aislado por sección para consultas abiertas y **WASM/TypeScript en el navegador** para compilar PDFs LaTeX.

---

## Trade-offs Reales de Operar a `$0.00/mes`

Mantener una plataforma viva en las capas gratuitas de GCP y Cloudflare es totalmente viable para sitios personales, **pero no es gratis en complejidad** ni vale para cualquier carga:

| Restricción | Qué Ocurre en la Práctica | Cómo lo Mitigo (y Cuándo No Encaja) |
| :--- | :--- | :--- |
| **Cold starts (`min_instance_count = 0`)** | Cloud Run escala a cero cuando no hay tráfico, añadiendo ~1–3s en la primera petición en frío. | `caches.default` + **espejo global Cloudflare KV** (SWR 15 min) + 24h `stale-if-error` en el Worker ocultan los *cold starts* en páginas públicas desde cualquier región, **pero las acciones IA no cacheadas siguen notando el arranque**. |
| **Techos de capa gratuita y cuotas** | Firestore Free (`1 GiB`, `50k lecturas/día`), Worker Free (`100k req/día`) y los límites RPM/TPM de APIs IA gratuitas se agotan rápido ante ráfagas. | Caché `SHA-256`, *rate-limiting* por sitio y global (`HTTP 429`), y sincronizaciones delta `ETag`/`SHA-256` en lugar de *polling* continuo. |
| **Código propio frente a servicios gestionados de pago** | Evitar `Cloud SQL` (`~$15/mes`), `GCP External ALB` (`~$18/mes`), `VPC Connectors` (`~$15/mes`) y contenedores pesados `TeXLive`/`Chromium` (`~$15/mes`) ahorra `~$75–110/mes`. | Renuncias a `JOIN`s relacionales SQL, mantienes un Worker LB propio + renderizador PDF `moderncv` en navegador y debes respetar límites de lotes en Firestore. |
| **Tipo de carga adecuada** | Encaja muy bien en portfolios, laboratorios de ingeniería y webs de tráfico bajo o moderado. | **No es la arquitectura adecuada** si necesitas p99 `<50 ms` garantizado sin *cold starts*, transacciones SQL complejas o tráfico SaaS masivo. |

---

## Visión General del Sistema (`$0.00/mes` Multi-Cloud)

![Arquitectura Multi-Cloud AI Web & Portfolio Engine](docs/diagrams/es/01-system-overview-cloud-hero.jpg)

> Versión vectorial SVG: [`01-system-overview-cloud.svg`](docs/diagrams/es/01-system-overview-cloud.svg) · Desglose técnico: [`docs/diagrams/DIAGRAMS_GUIDE.md`](docs/diagrams/DIAGRAMS_GUIDE.md) · Suite en español ([`docs/diagrams/es/`](docs/diagrams/es/)) e inglés ([`docs/diagrams/`](docs/diagrams/))

---

## Sitios en Producción (Dogfooding en `flm33p.com`)

Todas las webs públicas siguientes se planifican, generan y operan directamente desde el panel privado (`studio.flm33p.com`), sin casos de uso hardcodeados en el motor:

| Sitio / Superficie                    | Dominio / Ruta                                                                     | Motores de Runtime Utilizados                                                                                              | Estado                      |
| :------------------------------------ | :--------------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------- | :-------------------------- |
| **Panel Admin Privado**               | `studio.flm33p.com` *(Cloudflare Zero Trust)*                                      | SPA Flutter Web + Proxy Node 22 OIDC + Passkeys WebAuthn + Consola SSE en vivo                                             | **En producción (Privado)** |
| **Demo Pública Aislada**              | [`builder.flm33p.com`](https://builder.flm33p.com)                                 | VPC aislada `demo-isolated-vpc` (`0` roles IAM, `0` secretos, modo demo offline)                                           | **En producción**           |
| **Portfolio Personal y Adaptador CV** | [`flm33p.com`](https://flm33p.com) *(Raíz Apex)*                                   | Catálogo Firestore (`0` tokens) + RAG aislado de CV + PDF `moderncv` en navegador                                          | **En producción**           |
| **Showcase del Proyecto (Este Repo)** | [`gcp-agentic-web-builder.flm33p.com`](https://gcp-agentic-web-builder.flm33p.com) | Landing editorial + RAG técnico alimentado directamente por este repositorio                                               | **En producción**           |
| **Comparador de Portátiles**          | [`laptop-comparator.flm33p.com`](https://laptop-comparator.flm33p.com)             | Motor de decisión de IA (modelos tipo `gemini-decision-1` / `Clef`) con rúbricas calibradas y modo A/B                     | **En producción**           |
| **Radar de Novedades IA & Cloud**     | [`ai-news.flm33p.com`](https://ai-news.flm33p.com)                                 | Sync diario `markdown.new` (`ETag`/`SHA-256`) + parcheo quirúrgico + catálogo `0` tokens + RAG acotado a fuentes oficiales | **En producción**           |
| **AI Systems & Product Studio**       | [`ai-flagship-studio.flm33p.com`](https://ai-flagship-studio.flm33p.com)           | Escaparate editorial full-power ejercitando las 5 secciones especiales y cambio de temas en vivo                           | **En producción**           |

> [!TIP]
> El paquete completo de textos y configuración base para generar la web showcase del proyecto y tu portfolio desde `studio.` está en [`docs/archive/PORTFOLIO_SITE_PACK.md`](docs/archive/PORTFOLIO_SITE_PACK.md).

---

## Vídeos Explicativos *(En Producción)*

Estoy preparando dos vídeos breves, cada uno en **español e inglés** con subtítulos dinámicos (`ES` y `EN`, 4 versiones en total):

| Vídeo | Formato y Público | Contenido | Estado |
| :--- | :--- | :--- | :--- |
| **1. Historia y Demo en Vivo del Estudio** | **~60s** · ES y EN *(subtítulos dinámicos)* · Reclutadores y Builders | Por qué lo construí, flujo de generación en 1 paso desde `studio.` y recorrido por las webs desplegadas | **En Producción** |
| **2. Arquitectura y Trade-offs `$0/mes`** | **~90s** · ES y EN *(subtítulos dinámicos)* · Cloud / Platform / AI Engineers | Control vs Data Plane, Modelos de Decisión vs LLMs generativos, Harness SSE, IAM Zero-Bearer y trade-offs reales de la capa gratuita | **En Producción** |

---

## Qué Hay Construido por Debajo (5 Áreas Técnicas)

| Área | Qué se ha Construido | Puntos Clave | Documentación |
| :--- | :--- | :--- | :--- |
| **1. FinOps Multi-Cloud a `$0.00/mes`** | Cloud Run v2 (`min=0`, `cpu_idle=true`), Firestore DB+Vector en lugar de Cloud SQL, Cloudflare Worker LB + **KV global** + `caches.default` en lugar de GCP ALB, Direct VPC Egress y PDF en cliente. | `~$75–110/mes → $0.00/mes`; presupuesto `$2` → Pub/Sub → Telegram; sincronizaciones delta `ETag`/`SHA-256`. | [Análisis FinOps](docs/FINOPS_COST_ANALYSIS.md) |
| **2. Inferencia Dual y Aislamiento de Planos** | Separación estricta entre `studio.` (Control Plane) y `*.flm33p.com` (Data Plane). Catálogo BD 0-tokens, modelos de decisión (`gemini-decision-1` / `Clef` / `Jev`), pool de hasta 3 modelos generativos (LLMs) + RAG por `section_id`, y PDF `moderncv` en navegador. | `0` tokens de salida en modelos de decisión (`noul`/`choice`/`score`); rate limit global `120 rpm` + límite por web; caché `SHA-256` LRU/TTL. | [Guía de Arquitectura](docs/ARCHITECTURE.md) |
| **3. Harness Agéntico Nativo en Python** | Pipeline SSE acotado de 7 pasos (`1800s` Cloud Run + relevo `HANDOFF`), `SkillRegistry` bajo demanda (4 skills), marcado 1-shot (`<!-- AWB_BLOCK -->`), saneo Rust `nh3`, validador a 0 tokens y parcheo quirúrgico. | **9 temas WCAG AA** + importador `DESIGN.md` + **18 efectos React Bits** (`/preview/fx`) + **12 fuentes `.woff2` autoalojadas** + Cloud Translation v3 (`500k` chars/mes gratis). | [Guía de Arquitectura](docs/ARCHITECTURE.md) |
| **4. Seguridad Zero-Bearer y Guardarraíles** | `awb-backend` cerrado (`roles/run.invoker`, sin `allUsers`), Passkeys WebAuthn zero-config (`HKDF-SHA256` → `Ed25519`), bóveda `AES-256-GCM`, **8 Service Accounts con mínimo privilegio**, `demo-isolated-vpc`, proxy *same-origin* para PDFs/imágenes `<= 5 MB` (oculta GCS) + rate limit por IP, guardarraíles de alcance IA y anti-SSRF. | `0` claves IAM estáticas; `0` lecturas en claro de secretos; cuenta `awb-mcp-client-sa` sin roles restringida a `/mcp/sse`. | [Seguridad y Amenazas](docs/SECURITY_AND_THREAT_MODEL.md) |
| **5. DevSecOps, Chaos y Observabilidad** | CI paralelo (`Gitleaks`, `Ruff`, `Bandit`, `pip-audit`, `Pytest`, `Astro + Deno`, `Flutter`, `Trivy`), CD Keyless WIF OIDC fijado a `main`, 3 experimentos Chaos con Locust, telemetría cookieless HMAC y Grafana Cloud + Telegram. | **229 tests backend**; generación determinista **1:1 OpenAPI 3.1 → Dart y TS**. | [Diagrama DevSecOps y Chaos](docs/diagrams/es/06-devsecops-ci-cd-and-chaos.svg) |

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

* **[Referencia de Arquitectura (v4)](docs/ARCHITECTURE.md)** — Documento técnico vigente con los diagramas SVG de arquitectura integrados.
* **[Guía de Despliegue Completo (`DEPLOYMENT.md`)](docs/DEPLOYMENT.md)** — Runbook completo paso a paso (Bootstrap GCP Keyless, Terraform Fase 1 y 2, CI/CD WIF, Cloudflare Zero Trust, Grafana Cloud Free Tier y puente MCP local).
* **[Guía Técnica de Diagramas (`DIAGRAMS_GUIDE.md`)](docs/diagrams/DIAGRAMS_GUIDE.md)** — Resumen visual y notas detalladas de ingeniería para las 6 láminas (EN + ES).
* **[Arquitectura de Seguridad y Modelo de Amenazas](docs/SECURITY_AND_THREAT_MODEL.md)** — Matriz STRIDE, mínimo privilegio de las 8 Service Accounts, Passkeys WebAuthn, Bóveda y Guardarraíles IA.
* **[Análisis FinOps (`$0.00/mes`)](docs/FINOPS_COST_ANALYSIS.md)** — Comparativa detallada frente a arquitecturas cloud estándar (`$75–110/mes`).
* **[Índice Temático de Decisiones (ADR-001 a ADR-063)](docs/ADR_INDEX.md)** — Resumen ejecutivo para entrevistas de System Design.
* **[Bitácora Viva de Progreso](docs/PROGRESS.md)** · **[Archivo (`PRD_MASTER`, `HARNESS_ARCHITECTURE`, `PORTFOLIO_SITE_PACK`)](docs/archive/)** · **[Política de Seguridad](SECURITY.md)** · **[Reglas Agénticas (`AGENTS.md`)](AGENTS.md)**

---

## Licencia

Publicado bajo [Licencia MIT](LICENSE). Los datos personales, claves y configuraciones privadas de sitios quedan siempre fuera del control de versiones.
