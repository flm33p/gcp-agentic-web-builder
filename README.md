<div align="center">

# AI Web & Portfolio Engine (`gcp-agentic-web-builder`)

**Self-hosted multi-tenant agentic web studio & dual-inference runtime engineered to operate at $0.00/month on GCP & Cloudflare Always-Free Tiers.**

🇬🇧 **English** | 🇪🇸 [Leer en Español](README.es.md)

[![DevSecOps CI/CD](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/flm33p/gcp-agentic-web-builder/actions/workflows/ci-cd.yml)
![Python 3.12](https://img.shields.io/badge/Python-3.12%20%2B%20uv-3776AB?logo=python&logoColor=white)
![FastAPI + FastMCP](https://img.shields.io/badge/FastAPI-OpenAPI%203.1%20%2B%20FastMCP-009688?logo=fastapi&logoColor=white)
![Astro + React](https://img.shields.io/badge/Astro%205-%2B%20React%2019%20Islands-BC52EE?logo=astro&logoColor=white)
![Flutter Web](https://img.shields.io/badge/Flutter%20Web-Admin%20SPA-02569B?logo=flutter&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-Keyless%20OIDC-844FBA?logo=terraform&logoColor=white)
![FinOps $0/mo](https://img.shields.io/badge/FinOps-%240.00%2Fmonth-10B981)
![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)

[Live Platform (`flm33p.com`)](https://flm33p.com) · [Isolated Demo (`builder.flm33p.com`)](https://builder.flm33p.com) · [Architecture](docs/ARCHITECTURE.md) · [Security & Threat Model](docs/SECURITY_AND_THREAT_MODEL.md) · [FinOps $0/mo](docs/FINOPS_COST_ANALYSIS.md)

</div>

---

## Why This Project Exists

Conventional AI website builders suffer from three architectural flaws:
1. **One generative LLM for everything**: burning output tokens and adding latency on structured classification or evaluation tasks where a **System 1 Decision Model** runs in ~50–200 ms with **0 output tokens billed**.
2. **Flat static HTML without data architecture**: no distinction between zero-token database collections (filterable catalogs), scoped semantic vector indexes (RAG), and private CDN-backed multimedia.
3. **Shared quotas & fragile cloud costs**: exposing admin billing quotas to public traffic spikes, or relying on paid infrastructure (`Cloud SQL`, `GCP External ALB`, `Serverless VPC Connectors`, heavy Chromium/TeXLive containers).

**AI Web & Portfolio Engine** solves this with a **1-step Unified Agentic Studio (Flutter Web)**, a **native Python 7-step SSE Harness (FastAPI + `nh3`)**, an **isolated Multi-Tenant Public Web Engine (Astro SSR + React Islands)**, and **Keyless Multi-Cloud Infrastructure (Terraform on GCP + Cloudflare)**.

---

## System Overview (`$0.00/mo` Multi-Cloud)

![AI Web & Portfolio Engine Multi-Cloud Architecture](docs/diagrams/01-system-overview-cloud.svg)

> Diagram breakdown & technical notes: [`docs/diagrams/DIAGRAMS_GUIDE.md`](docs/diagrams/DIAGRAMS_GUIDE.md) · Full visual suite in [`docs/diagrams/`](docs/diagrams/)

---

## Video Walkthroughs *(Coming Soon)*

| Track | Target Audience | Scope | Status |
| :--- | :--- | :--- | :--- |
| **1. Product Pitch & Studio Demo** *(~75–90s · 16:9 & 9:16)* | Recruiters, PMs & Stakeholders | Problem solved, live 1-step Obsidian Studio workflow, 4 dogfooding sites, `$0/mo` proof | Planned |
| **2. Technical Architecture Deep Dive** *(~3 min · 1080p)* | Staff / Cloud / AI Engineers | Control vs Data Plane, System 1 vs System 2 Pool, 7-step SSE Harness, Zero-Bearer IAM & Chaos Locust | Planned |

---

## Five Pillars of Engineering

| Pillar | What Was Engineered | Key Numbers & Trade-offs | Deep Dive |
| :--- | :--- | :--- | :--- |
| **1. `$0.00/mo` Multi-Cloud FinOps** | Cloud Run v2 (`min=0`, `cpu_idle=true`), Firestore DB+Vector replacing Cloud SQL (`-$15/mo`), Cloudflare Worker LB + `caches.default` + `stale-if-error` replacing GCP ALB (`-$18/mo`), Direct VPC Egress (`-$15/mo`), client-side `moderncv` PDF renderer (`-$15/mo`). | **\$75–110/mo → \$0.00/mo**; `$2` Billing Budget with `0.1` early Pub/Sub → Telegram alert; 6h `ETag`/`SHA-256` sync (`-83%` cold starts). | [FinOps Analysis](docs/FINOPS_COST_ANALYSIS.md) |
| **2. Dual Inference & Plane Isolation** | Strict isolation between **Control Plane** (`studio.flm33p.com`) and **Data Plane** (`*.flm33p.com`). Four runtime engines: 0-token Catalog DB, System 1 (`gemini-decision-1` / Cloudflare `Clef` / Ollama `/v1/systemone` / `Jev`), System 2 up to 3-model Pool (round-robin + failover + shared cache) + `section_id` RAG, and client-side `moderncv` PDF. | **0 output tokens** on System 1 (`noul`/`choice`/`score`); global `120 rpm` + per-site rate limit; `SHA-256` LRU/TTL cache. | [Architecture Guide](docs/ARCHITECTURE.md) |
| **3. Native Python Agentic Harness (v3/v4)** | 7-step bounded SSE pipeline (`1800s` Cloud Run + `HANDOFF` auto-resume), lazy 4-skill `SkillRegistry`, 1-shot delimited markup (`<!-- AWB_BLOCK -->`), Rust `nh3` HTML5 sanitizer, 0-token deterministic validator + max 1 repair, surgical post-publish patching (`<!-- AWB_PATCH -->`), 10-version rollback. | **9 WCAG AA themes** (`minimal`..`showcase`) + `DESIGN.md` parser + **18 React Bits** (`/preview/fx`) + **12 self-hosted `.woff2` fonts** + Cloud Translation v3 (500k chars/mo Free). | [Architecture Guide](docs/ARCHITECTURE.md) |
| **4. Zero-Bearer Security & Guardrails** | Closed `awb-backend` (`roles/run.invoker`, zero `allUsers`), Zero-Config WebAuthn Passkeys (`HKDF-SHA256` → `Ed25519`, `__Host-awb_session` cookie), `AES-256-GCM` Secret Vault in Firestore, **8 dedicated Service Accounts** (0 JSON keys), isolated `demo-isolated-vpc`, 2-stage `<allowed_task>` guardrails, Anti-SSRF `SafeWebContextService`. | **0 static IAM keys**; 0 plaintext secret reads; dedicated zero-role `awb-mcp-client-sa` scoped exclusively to `/mcp/sse`. | [Security & Threat Model](docs/SECURITY_AND_THREAT_MODEL.md) |
| **5. DevSecOps, Chaos & Observability** | Parallel CI (`Gitleaks`, `Ruff`, `Bandit`, `pip-audit`, `Pytest`, `Astro + Deno`, `Flutter`, `Trivy Docker+IaC`) + Keyless GitHub WIF OIDC pinned to `main`; 3 Locust Chaos experiments; cookieless HMAC telemetry + `Grafana Cloud Free Tier` + Telegram SRE alerts. | **193+ backend unit/integration tests**; deterministic **1:1 OpenAPI 3.1 → Dart & TS** codegen (**62 paths, 71 ops, 176 schemas**); 0 Bandit issues. | [DevSecOps & Chaos Diagram](docs/diagrams/06-devsecops-ci-cd-and-chaos.svg) |

---

## Dogfooding Showcase (`flm33p.com`)

Rather than hardcoding templates, the platform itself is used from `studio.flm33p.com` to plan, generate, and operate the live showcase sites:

| Site / Surface | Domain / Route | Runtime Engines Used | Status |
| :--- | :--- | :--- | :--- |
| **Private Admin Studio** | `studio.flm33p.com` *(Cloudflare Zero Trust)* | Flutter Web SPA + Node 22 OIDC Proxy + WebAuthn Passkeys + Live SSE Console | **Live (Private)** |
| **Isolated Interactive Demo** | [`builder.flm33p.com`](https://builder.flm33p.com) | Isolated `demo-isolated-vpc` (`0` IAM roles, `0` secrets, deterministic offline preview) | **Live** |
| **1. Personal Engineering Portfolio** | [`flm33p.com`](https://flm33p.com) *(Root Apex)* | Firestore `projects` Catalog (0-tok) + Scoped RAG + Client-Side `moderncv` PDF CV Adapter | **Dogfooding Target** |
| **2. GitHub Repo Landing + Media** | `repo.flm33p.com` *(Subdomain)* | GitHub API `ETag` Sync + Private GCS `302` Signed GET Media Gallery + Repo RAG | **Dogfooding Target** |
| **3. Laptop Comparator (System 1)** | `comparador.flm33p.com` *(Subdomain)* | System 1 Decision Engine (`gemini-decision-1` / `Clef` / Ollama) with calibrated `component`/`alert`/`verdict` rubrics | **Dogfooding Target** |
| **4. AI News Radar** | `noticias.flm33p.com` *(Subdomain)* | Cloud Scheduler (6h) + `markdown.new` `ETag`/`SHA-256` Delta + Surgical `sync_sources` Patching | **Dogfooding Target** |

> [!TIP]
> Ready-to-ingest content, catalog items, `<allowed_task>` guardrails, and System 1 rubrics for generating both the project showcase site and the personal portfolio from `studio.` are documented in [`docs/archive/PORTFOLIO_SITE_PACK.md`](docs/archive/PORTFOLIO_SITE_PACK.md).

---

## Monorepo Architecture

```text
gcp-agentic-web-builder/
├── backend/         # Python 3.12 + uv + FastAPI + FastMCP (/mcp/sse) + Harness SSE + Dual Gateways
├── web_engine/      # Astro 5 SSR + React 19 Islands + Tailwind + 18 React Bits + Client moderncv PDF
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

* **[Architecture Reference (v4 / ADR-063)](docs/ARCHITECTURE.md)** — Canonical technical guide with embedded bespoke SVG architecture diagrams.
* **[Production Deployment Guide (`DEPLOYMENT.md`)](docs/DEPLOYMENT.md)** — Complete end-to-end runbook (GCP Keyless Bootstrap, Terraform Phase 1 & 2, WIF CI/CD, Cloudflare Zero Trust, Grafana Cloud Free Tier & Local MCP).
* **[Visual Diagrams Guide (`DIAGRAMS_GUIDE.md`)](docs/diagrams/DIAGRAMS_GUIDE.md)** — Engineering breakdown & technical notes for all 6 EN + 6 ES SVG diagrams.
* **[Security Architecture & Threat Model](docs/SECURITY_AND_THREAT_MODEL.md)** — STRIDE matrix, 8-SA least-privilege IAM, WebAuthn Passkeys, Vault & AI Guardrails.
* **[FinOps `$0/mo` Cost Analysis](docs/FINOPS_COST_ANALYSIS.md)** — Line-by-line engineering trade-offs vs conventional `$75–110/mo` cloud stacks.
* **[ADR Index (ADR-001 to ADR-063)](docs/ADR_INDEX.md)** — Thematic architectural decision log structured for System Design interviews.
* **[Live Engineering Log](docs/PROGRESS.md)** · **[Archive (`PRD_MASTER`, `HARNESS_ARCHITECTURE`, `PORTFOLIO_SITE_PACK`)](docs/archive/)** · **[Security Policy](SECURITY.md)** · **[Agent Rules (`AGENTS.md`)](AGENTS.md)**

---

## License

Released under the [MIT License](LICENSE). All personal data, credentials, and private site configurations remain strictly excluded from version control.
