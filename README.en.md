<div align="center">

# AI Web & Portfolio Engine (`gcp-agentic-web-builder`)

**I built this self-hosted platform to centralize and run my own AI-powered websites—while learning GCP, Cloudflare, FastAPI, agentic harnesses, MCP, and DevSecOps in depth under a real `$0.00/month` Always-Free constraint.**

🇪🇸 [Leer en Español](README.md) | 🇬🇧 **English**

[![DevSecOps CI/CD](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml)
![Python 3.12](https://img.shields.io/badge/Python-3.12%20%2B%20uv-3776AB?logo=python&logoColor=white)
![FastAPI + FastMCP](https://img.shields.io/badge/FastAPI-OpenAPI%203.1%20%2B%20FastMCP-009688?logo=fastapi&logoColor=white)
![Astro + React](https://img.shields.io/badge/Astro%205-%2B%20React%2019%20Islands-BC52EE?logo=astro&logoColor=white)
![Flutter Web](https://img.shields.io/badge/Flutter%20Web-Admin%20SPA-02569B?logo=flutter&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-Keyless%20OIDC-844FBA?logo=terraform&logoColor=white)
![FinOps $0/mo](https://img.shields.io/badge/FinOps-%240.00%2Fmonth-10B981)
![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)

[Live Portfolio (`flm33p.com`)](https://flm33p.com) · [Project Showcase](https://gcp-agentic-web-builder.flm33p.com) · [Isolated Demo (`builder.flm33p.com`)](https://builder.flm33p.com) · [Architecture](docs/ARCHITECTURE.md) · [Security & Threat Model](docs/SECURITY_AND_THREAT_MODEL.md) · [FinOps $0/mo](docs/FINOPS_COST_ANALYSIS.md)

</div>

---

## Why I Built This

I started this project with two straightforward goals:

1. **A practical daily tool**: I wanted a single private control panel (`studio.flm33p.com`) to create, iterate, and operate my own websites (such as my portfolio or project landing pages) on top of a major cloud's free tier while keeping the flexibility to migrate easily—which is why I chose Flutter for the control panel, making it easy to bring to a desktop or mobile app as well.
2. **A real production learning lab**: it serves as a live lab to learn how to maintain a real production app, continuously improve its security and monitoring, and adopt new AI capabilities—while going deep on **GCP** (`Cloud Run v2`, `Firestore` + Vector Search, `GCS` Signed URLs, Keyless `IAM OIDC`), **Cloudflare** (`Workers`, `caches.default`, `Zero Trust`), **FastAPI + Pydantic v2**, **native Python agentic harnesses** (SSE streaming, `nh3` sanitization, deterministic validation), **FastMCP**, and **DevSecOps / Chaos Engineering**.

To keep everything fast and free, the architecture follows one core rule: **strictly isolate the Admin Control Plane from the Public Data Plane**, and route each task to the lightest engine that gets the job done—AI-free database collections for catalogs (direct reads, no AI model), **fast, low-latency AI decision models** for structured evaluations, a **pool of generative LLMs** + section-isolated RAG for open-ended queries, and **browser-side WASM/TypeScript** for LaTeX-to-PDF rendering.

---

## Video Walkthroughs

Two short videos in **English** with dynamic subtitles:

| Video | Format & Audience | Scope | Watch on YouTube |
| :--- | :--- | :--- | :--- |
| **1. AI Website Creator on GCP + Cloudflare** | **~60s** · English · dynamic subtitles · Recruiters & Builders | Why I built it, 1-step site generation in `studio.`, and live tour of the deployed sites | <a href="https://youtu.be/CuGVVQYejR4"><img src="docs/img/videos/video1-en.png" width="240" alt="AI Website Creator on GCP + Cloudflare"></a> |
| **2. Website Architecture & Trade-offs on GCP (Free Tier)** | **~90s** · English · dynamic subtitles · Cloud / Platform / AI Engineers | Control vs Data Plane, Decision Models vs Generative LLMs, SSE Harness, Zero-Bearer IAM, and real Free-Tier trade-offs | <a href="https://youtu.be/2_FzNZ9HqvQ"><img src="docs/img/videos/video2-en.png" width="240" alt="Website Architecture & Trade-offs on GCP"></a> |

---

## Real Trade-offs of Running at `$0.00/mo`

Operating perpetually on GCP and Cloudflare Always-Free tiers is very doable for personal sites, **but it is not magic**—it comes with real engineering trade-offs:

| Constraint | What Happens in Practice | How I Mitigate It (and When It Doesn't Fit) |
| :--- | :--- | :--- |
| **Cold starts (`min_instance_count = 0`)** | Cloud Run scales to zero when idle, adding ~1–3s latency on the first cold request. | Cloudflare Worker `caches.default` + 24h `stale-if-error` masks cold starts on public HTML reads, **but uncached AI actions still feel the initial spin-up**. |
| **Always-Free quota ceilings** | Firestore Free (`1 GiB`, `50k reads/day`), Worker Free (`100k req/day`), and free-tier LLM RPM/TPM limits can saturate quickly under bursts. | `SHA-256` response caching, per-site + global rate limits (`HTTP 429`), and `ETag`/`SHA-256` delta syncs instead of frequent polling. |
| **Extra glue code over paid managed services** | Avoiding `Cloud SQL` (`~$15/mo`), `GCP External ALB` (`~$18/mo`), `VPC Connectors` (`~$15/mo`), and heavy `TeXLive`/`Chromium` containers (`~$15/mo`) saves `~$75–110/mo`. | You lose relational SQL `JOIN`s, maintain a custom Worker LB + `moderncv` browser PDF renderer, and need strict Firestore batch/document limits. |
| **Workload scope** | Works great for personal portfolios, engineering labs, and low-to-moderate traffic sites. | **Not the right fit** if you need guaranteed `<50ms` p99 without cold starts, complex relational SQL transactions, or high-volume SaaS traffic. |

---

## System Overview (`$0.00/mo` Multi-Cloud)

![AI Web & Portfolio Engine Multi-Cloud Architecture](docs/diagrams/01-system-overview-cloud-hero.jpg)

> Vector SVG version: [`01-system-overview-cloud.svg`](docs/diagrams/01-system-overview-cloud.svg) · Diagram breakdown & engineering notes: [`docs/diagrams/DIAGRAMS_GUIDE.md`](docs/diagrams/DIAGRAMS_GUIDE.md) · Full visual suite in [`docs/diagrams/`](docs/diagrams/)

---

## Live Sites — Dogfooding on `flm33p.com`

Every public site below is planned, generated, and operated directly from the private studio (`studio.flm33p.com`)—nothing is hardcoded into the engine:

| Site / Surface | Domain / Route | Runtime Engines Used | Status |
| :--- | :--- | :--- | :--- |
| **Private Admin Studio** | `studio.flm33p.com` *(Cloudflare Zero Trust)* | Flutter Web SPA + Node 22 OIDC Proxy + WebAuthn Passkeys + Live SSE Console | **Live (Private)** |
| **Isolated Public Demo** | [`builder.flm33p.com`](https://builder.flm33p.com) | Isolated `demo-isolated-vpc` (`0` IAM roles, `0` secrets, deterministic offline preview) | **Live** |
| **Personal Portfolio & CV Adapter** | [`flm33p.com`](https://flm33p.com) *(Root Apex)* | Firestore catalog (`0` tokens) + Scoped CV RAG + Browser-side `moderncv` PDF renderer | **Live** |
| **Project Showcase (This Repo)** | [`gcp-agentic-web-builder.flm33p.com`](https://gcp-agentic-web-builder.flm33p.com) | Editorial showcase + Technical RAG grounded directly in this repository | **Live** |
| **Laptop Comparator** | [`laptop-comparator.flm33p.com`](https://laptop-comparator.flm33p.com) | AI Decision Engine (models like `gemini-decision-1` / `Clef`) with calibrated rubrics & A/B mode | **Live** |
| **AI & Cloud News Radar** | [`ai-news.flm33p.com`](https://ai-news.flm33p.com) | Daily `markdown.new` sync (`ETag`/`SHA-256`) + surgical patching + `0`-token catalog + official-source RAG | **Live** |
| **AI Systems & Product Studio** | [`ai-flagship-studio.flm33p.com`](https://ai-flagship-studio.flm33p.com) | Full-power editorial showcase exercising all 5 special sections and live theme switching | **Live** |

> [!TIP]
> Ready-to-ingest copy and baseline configuration specs for generating the project showcase and portfolio sites from `studio.` live in [`docs/archive/PORTFOLIO_SITE_PACK.md`](docs/archive/PORTFOLIO_SITE_PACK.md).

---

## Under the Hood (5 Engineering Areas)

| Area | What I Built | Key Details | Deep Dive |
| :--- | :--- | :--- | :--- |
| **1. `$0.00/mo` Multi-Cloud FinOps** | Cloud Run v2 (`min=0`, `cpu_idle=true`), Firestore DB+Vector instead of Cloud SQL, Cloudflare Worker LB + `caches.default` instead of GCP ALB, Direct VPC Egress, and browser PDF compilation. | `~$75–110/mo → $0.00/mo`; `$2` Billing Budget → Pub/Sub → Telegram early alert; scheduled `ETag`/`SHA-256` delta syncs. | [FinOps Analysis](docs/FINOPS_COST_ANALYSIS.md) |
| **2. Dual Inference & Plane Isolation** | Hard isolation between `studio.` (Control Plane) and `*.flm33p.com` (Data Plane). Direct-read Catalog DB, AI decision models (`gemini-decision-1` / `Clef` / `Jev`), up to 3-model generative LLM pool + `section_id` RAG, and client `moderncv` PDF. | Low-latency decision models (`noul`/`choice`/`score`, ~50–200 ms); global `120 rpm` + per-site rate limit; `SHA-256` LRU/TTL cache. | [Architecture Guide](docs/ARCHITECTURE.md) |
| **3. Native Python Agentic Harness** | Bounded 7-step SSE pipeline (`1800s` Cloud Run + `HANDOFF` auto-resume), lazy 4-skill `SkillRegistry`, 1-shot delimited markup (`<!-- AWB_BLOCK -->`), Rust `nh3` sanitizer, 0-token validator, and surgical patching. | **9 WCAG AA themes** + `DESIGN.md` importer + **23 React Bits** (`/preview/fx`) + **12 self-hosted `.woff2` fonts** + Cloud Translation v3 (`500k` chars/mo Free). | [Architecture Guide](docs/ARCHITECTURE.md) |
| **4. Zero-Bearer Security & Guardrails** | Closed `awb-backend` (`roles/run.invoker`, zero `allUsers`), Zero-Config WebAuthn Passkeys (`HKDF-SHA256` → `Ed25519`), `AES-256-GCM` Secret Vault, **8 least-privilege Service Accounts**, isolated `demo-isolated-vpc`, scoped AI guardrails, anti-SSRF, and **11 manual-approval FastMCP tools**. | `0` static IAM JSON keys; `0` plaintext secret reads; dedicated zero-role `awb-mcp-client-sa` scoped exclusively to `/mcp/sse`. | [Security & Threat Model](docs/SECURITY_AND_THREAT_MODEL.md) |
| **5. DevSecOps, Chaos & Observability** | Parallel CI (`Gitleaks`, `Ruff`, `Bandit`, `pip-audit`, `Pytest`, `Astro + Deno`, `Flutter`, `Trivy`), Keyless GitHub WIF OIDC pinned to `main`, 3 Locust Chaos experiments, cookieless HMAC telemetry, and Grafana Cloud + Telegram. | **211+ backend tests**; deterministic **1:1 OpenAPI 3.1 → Dart & TS** codegen. | [DevSecOps & Chaos Diagram](docs/diagrams/06-devsecops-ci-cd-and-chaos.svg) |

---

## Monorepo Architecture

```text
gcp-agentic-web-builder/
├── backend/         # Python 3.12 + uv + FastAPI + FastMCP (/mcp/sse) + Harness SSE + Dual Gateways
├── web_engine/      # Astro 5 SSR + React 19 Islands + Tailwind + 23 React Bits + Client moderncv PDF
├── admin_panel/     # Flutter Web SPA (Obsidian Studio MVVM) + Node 22 OIDC/Passkey Proxy
├── infra/           # 7 Terraform modules (GCP Cloud Run v2, Firestore, GCS, IAM OIDC, Ops, Cloudflare)
├── chaos/           # Isolated Locust Chaos suite (Traffic Flood 429, Ollama Blackout, Fault 500 -> TG)
├── docs/            # Curated architecture, deployment, security & FinOps guides (plus diagrams/ and archive/)
├── scripts/         # SVG diagram generator, Firestore GCS backup scripts, Stdio OIDC MCP bridge
└── .github/         # Keyless DevSecOps CI/CD pipeline (Gitleaks, Bandit, pip-audit, Trivy, WIF OIDC)
```

| Module | README | Stack |
| :--- | :--- | :--- |
| **Backend & MCP Engine** | [`backend/README.md`](backend/README.md) | Python 3.12, `uv`, FastAPI, Pydantic v2, `google-genai`, `nh3`, `pypdf`, FastMCP |
| **Public Web Engine** | [`web_engine/README.md`](web_engine/README.md) | Astro 5 SSR, React 19, Tailwind CSS, Deno tests, pure-browser `moderncv` PDF |
| **Admin Control Panel** | [`admin_panel/README.md`](admin_panel/README.md) | Flutter Web (MVVM), Node 22 OIDC/WebAuthn Proxy, OpenAPI 1:1 Dart codegen |
| **Infrastructure as Code** | [`infra/README.md`](infra/README.md) | Terraform >= 1.8, 7 modular GCP + Cloudflare modules, `hybrid_lb.js` Worker |
| **Chaos Engineering** | [`chaos/README.md`](chaos/README.md) | Locust (`inprocess` deterministic runner & `live` HTTP mode) |

---

## Quick Start (Local Docker Compose)

1. **Copy environment template**:
   ```bash
   cp .env.example .env
   ```
   *(Review `SECRET_VAULT_KEY`, `GCP_PROJECT_ID`, and optional local Ollama or Telegram tokens. Never commit `.env`.)*

2. **Start FastAPI backend + Firestore Emulator**:
   ```bash
   docker compose up --build
   ```
   - Backend API & OpenAPI Docs: `http://localhost:8080/docs`
   - Health & Circuit Breakers: `http://localhost:8080/health`
   - FastMCP SSE endpoint: `http://localhost:8080/mcp/sse`

3. **Run Backend Tests & Linters (`uv`)**:
   ```bash
   cd backend
   uv sync --all-extras
   uv run ruff check .
   uv run bandit -r app -ll
   uv run pytest -q
   ```
   *(On Windows, run `pytest` outside restricted sandboxes per [`AGENTS.md`](AGENTS.md) §2 so `asyncio`/`anyio` loopback sockets do not block.)*

4. **Regenerate & Verify SVG Architecture Diagrams**:
   ```bash
   python scripts/generate_diagrams.py --verify
   ```

---

## Production Deployment (`$0.00/mo` Keyless GCP + Cloudflare)

Full step-by-step commands, Terraform variables, and GitHub Actions setup are documented in **[`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md)**. Summary of the 4-stage keyless rollout:

1. **GCP Keyless Bootstrap**: Create a versioned GCS bucket for remote `tfstate` and a `terraform-deployer` Service Account accessed via IAM impersonation (0 static JSON keys).
2. **Terraform Phase 1 (GCP Base, `enable_cloudflare = false`)**: Initialize Secret Manager (`awb-secret-vault-key` piped via `stdin`), provision 8 least-privilege Service Accounts + Workload Identity Federation, Firestore + vector indexes, private GCS, Artifact Registry, 4 Cloud Run v2 placeholder services, Cloud Scheduler, and Budget alerts.
3. **Keyless CI/CD (GitHub Actions WIF OIDC)**: Configure `GCP_PROJECT_ID`, `GCP_REGION`, `PROJECT_PREFIX`, `GCP_WORKLOAD_IDENTITY_PROVIDER`, and `GCP_CD_SERVICE_ACCOUNT` repository variables, then run `.github/workflows/ci-cd.yml` (`push` to `main` or `workflow_dispatch` with `deploy_to_gcp = true`) to build and deploy real images.
4. **Terraform Phase 2 (Cloudflare Edge + Grafana)**: Set `enable_cloudflare = true` with `CLOUDFLARE_API_TOKEN` to activate wildcard DNS, Worker LB (`24h stale-if-error`), and Zero Trust Access on `studio.`, then connect **Grafana Cloud Free Tier** using `awb-grafana-ro-sa`.

---

## Documentation Index

* **[Architecture Reference (v4)](docs/ARCHITECTURE.md)** — Canonical technical guide with embedded bespoke SVG architecture diagrams.
* **[Production Deployment Guide (`DEPLOYMENT.md`)](docs/DEPLOYMENT.md)** — Complete end-to-end runbook (GCP Keyless Bootstrap, Terraform Phase 1 & 2, WIF CI/CD, Cloudflare Zero Trust, Grafana Cloud Free Tier & Local MCP).
* **[Visual Diagrams Guide (`DIAGRAMS_GUIDE.md`)](docs/diagrams/DIAGRAMS_GUIDE.md)** — Engineering breakdown & technical notes for all 6 EN + 6 ES SVG diagrams.
* **[Security Architecture & Threat Model](docs/SECURITY_AND_THREAT_MODEL.md)** — STRIDE matrix, 8-SA least-privilege IAM, WebAuthn Passkeys, Vault & AI Guardrails.
* **[FinOps `$0/mo` Cost Analysis](docs/FINOPS_COST_ANALYSIS.md)** — Line-by-line engineering trade-offs vs conventional `$75–110/mo` cloud stacks.
* **[ADR Index (ADR-001 to ADR-063)](docs/ADR_INDEX.md)** — Thematic architectural decision log structured for System Design interviews.
* **[Live Engineering Log](docs/PROGRESS.md)** · **[Archive (`PRD_MASTER`, `HARNESS_ARCHITECTURE`, `PORTFOLIO_SITE_PACK`)](docs/archive/)** · **[Security Policy](SECURITY.md)** · **[Agent Rules (`AGENTS.md`)](AGENTS.md)**

---

## License

Released under the [MIT License](LICENSE). All personal data, credentials, and private site configurations remain strictly excluded from version control.
