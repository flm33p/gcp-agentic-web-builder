# Kit de Dogfooding y Contenido para `flm33p.com` (`PORTFOLIO_SITE_PACK.md`)

> [!TIP]
> Paquete listo para usar directamente dentro de **`studio.flm33p.com`** (tu Panel de Control Admin) para operar por **dogfooding real** tres superficies clave:
> 1. **Pack A — Web Showcase del Proyecto** (`gcp-agentic-web-builder.flm33p.com`): landing editorial ligera en tono personal y honesto, trade-offs reales de `$0/mes`, diagramas/capturas/vídeos y **una única sección especial: RAG técnico alimentado por el código del repositorio**.
> 2. **Pack B — Entrada Flagship para tu Portfolio Personal** (`flm33p.com`) + evidencias verificables para el adaptador de CV (`moderncv`).
> 3. **Pack C — Radar Editorial IA & Cloud** (`ai-news.flm33p.com`): 7 fuentes oficiales diarias (`ETag`/`SHA-256`) + catálogo filtrable a 0 tokens + RAG restringido a dominios oficiales.

---

## PACK A — Web Showcase del Proyecto (`gcp-agentic-web-builder.flm33p.com`)

### A.1 Configuración Recomendada en el Estudio (`Crear Proyecto`, Bloques 1–4)

| Bloque en `studio.` | Configuración Recomendada |
| :--- | :--- |
| **Bloque 1 · Identidad y Fuentes** | • **`site_id` / Subdominio**: `gcp-agentic-web-builder` (`gcp-agentic-web-builder.flm33p.com`)<br>• **Topología**: `hybrid_load_balanced`<br>• **Fuente principal (Código + Docs)**: URL Repo GitHub `https://github.com/flm33p/gcp-agentic-web-builder` *(y opcionalmente `docs/ARCHITECTURE.md`, `docs/SECURITY_AND_THREAT_MODEL.md`, `docs/FINOPS_COST_ANALYSIS.md`, `docs/ADR_INDEX.md`)*<br>• **Medios para la Web (Signed URL)**:<br>&nbsp;&nbsp;1. Infografía principal Google Flow: `docs/diagrams/es/01-system-overview-cloud-hero.jpg` (y versión EN `docs/diagrams/01-system-overview-cloud-hero.jpg`)<br>&nbsp;&nbsp;2. Capturas/GIFs reales de `studio.` y las webs en vivo (Fase 4)<br>&nbsp;&nbsp;3. Vídeos explicativos de 60 s y 90 s (Fase 5) |
| **Bloque 2 · Sistema de Diseño e Idiomas** | • **Tema base**: **`showcase`** (*Editorial Showcase*, WCAG AA)<br>• **Idiomas**: **`ES + EN`** (bilingüe, `default_locale: es`)<br>• **`show_theme_selector`**: `true` (para probar la conmutación instantánea de estilos `--awb-*`)<br>• **Efectos React Bits (`custom`)**: `blur-text`, `gradient-text`, `count-up`, `spotlight-card`, `animated-content`, `dot-grid`. |
| **Bloque 3 · Conexiones y Cuotas** | • **Pool Webs / RAG**: 2–3 conexiones configuradas (failover + caché `SHA-256`)<br>• **Decisiones IA**: `gemini-decision-1` o Cloudflare `Clef`<br>• **`visitor_rate_limit_per_min`**: `30` |
| **Bloque 4 · Secciones Especiales** | **1 única sección especial**:<br>• **`rag` (`repo-rag`)**: *"Pregunta al repositorio"* (modo Markdown rico, sin LaTeX), alimentado directamente por el código y documentación de `flm33p/gcp-agentic-web-builder`.<br>*(Sin catálogo ni evaluador para mantener la web editorial, ligera y con consumo mínimo de cuotas).* |

---

### A.2 Instrucciones Generales Listas para Pegar (Bloque 1)

```text
Crea una landing page editorial limpia, cercana y técnicamente honesta en primera persona para presentar mi proyecto Open Source "AI Web & Portfolio Engine" (https://github.com/flm33p/gcp-agentic-web-builder).

Tono y narrativa (Builder's Lab — cero humo comercial):
- Habla en primera persona, con claridad y rigor de ingeniería.
- Explica la motivación real desde el principio: construí esta herramienta para tener un único panel privado (studio.flm33p.com) desde el que crear, iterar y operar mis propias webs (portfolio, landings de proyectos) aprovechando la capa gratuita de GCP y Cloudflare sin perder facilidad de migración (por eso Flutter para el panel de control), y a la vez como laboratorio vivo en producción para mejorar seguridad, monitorización y aplicar novedades de IA.
- Evita jerga opaca como "System 1" o "System 2": usa términos directos como "modelos de decisión" (0 tokens de salida), "modelos generativos (LLMs)", "consultas directas a base de datos (0 tokens)" y "compilación PDF en el navegador".

Estructura editorial recomendada (6-7 bloques frameless):
1. Hero limpio con título claro, subtítulo honesto en primera persona, métricas reales verificables ($0.00/mes Always-Free, 0 Claves JSON IAM, 211 Tests Backend, OpenAPI 3.1 1:1) y CTAs hacia el asistente del repositorio (#slot-sec-rag), la demo aislada (https://builder.flm33p.com) y GitHub.
2. Bloque "Por qué construí esto y cómo se organiza": explica la separación estricta entre el panel privado (Control Plane) y las webs públicas (Data Plane) junto a la infografía de arquitectura en 4 columnas (Entrada -> Cloudflare Edge -> GCP Cloud Run min=0 -> Firestore/GCS y Motores IA) usando la imagen subida en el catálogo multimedia.
3. Bloque "Trade-offs reales de operar a $0.00/mes": tabla o tarjetas honestas explicando los límites reales — cold starts de Cloud Run (~1-3s mitigados por caché 24h en Cloudflare pero visibles en llamadas IA en frío), techos Always-Free (Firestore 50k lect./día, Worker 100k req/día), código adicional frente a servicios gestionados de pago (sin JOINs SQL) y cuándo NO conviene usar esta arquitectura.
4. Galería de dogfooding y capturas/demos: presenta brevemente las webs reales operadas con este mismo motor (flm33p.com, laptop-comparator.flm33p.com, ai-news.flm33p.com, ai-flagship-studio.flm33p.com y builder.flm33p.com) con espacio limpio para capturas reales y los 2 vídeos cortos en producción (60 s demo y 90 s arquitectura en ES y EN).
5. Asistente RAG alimentado por el código del repositorio: monta [data-awb-slot="sec-rag"] precedido de una breve invitación a preguntar cualquier detalle técnico sobre el código, Terraform, seguridad Zero-Bearer, Passkeys o FinOps.
6. Sección compacta "Seguridad, DevSecOps y Resiliencia": resume 8 Service Accounts sin claves JSON, Passkeys WebAuthn, saneamiento HTML5 con nh3, CI/CD Keyless WIF (Gitleaks, Ruff, Bandit, pip-audit, Trivy), 3 pruebas Chaos con Locust y Grafana Cloud Free + alertas Telegram.
7. FAQ técnico en `<details class="awb-faq">` respondiendo dudas habituales (¿Por qué Firestore y no Cloud SQL? ¿Cómo evita XSS el HTML generado por IA? ¿Por qué Flutter para el panel admin y Astro para las webs públicas?).

Reglas estrictas:
- Usa las imágenes subidas en el catálogo multimedia exclusivamente vía sus rutas `/api/sites/{site_id}/media/{asset_id}`.
- No inventes métricas ni enlaces externos distintos de https://github.com/flm33p/gcp-agentic-web-builder, https://flm33p.com, https://builder.flm33p.com, https://laptop-comparator.flm33p.com, https://ai-flagship-studio.flm33p.com y https://ai-news.flm33p.com.
```

---

### A.3 Configuración del Bloque RAG (`sec-rag` / `repo-rag`)

* **Título sección (ES / EN)**: `Pregunta al Repositorio (RAG)` / `Ask the Repository (RAG)`
* **Modo**: `markdown` (`rag_mode: markdown_assistant`, sin botón de impresión ni LaTeX)
* **Fuentes vinculadas**: repositorio `https://github.com/flm33p/gcp-agentic-web-builder` (+ `docs/ARCHITECTURE.md`, `docs/SECURITY_AND_THREAT_MODEL.md`, `docs/FINOPS_COST_ANALYSIS.md`, `docs/ADR_INDEX.md`)
* **Guardarrail de alcance**: configúralo directamente en el Bloque 4 privado de `studio.flm33p.com` (se mantiene fuera del repositorio público por seguridad).
* **Chips de preguntas sugeridas para el visitante**:
  - *ES*:
    1. `¿Qué trade-offs reales asume la arquitectura para mantenerse en $0.00/mes?`
    2. `¿Cómo separa el backend el panel privado (Control Plane) de las webs públicas (Data Plane)?`
    3. `¿Cómo protege el motor el HTML generado por IA contra XSS y las peticiones contra SSRF?`
    4. `¿Cómo funciona el login con Passkeys WebAuthn y el despliegue Keyless WIF en Terraform?`
  - *EN*:
    1. `What real trade-offs does this architecture make to stay at $0.00/month?`
    2. `How does the backend isolate the private Control Plane from the public Data Plane?`
    3. `How does the engine prevent XSS in AI-generated HTML and SSRF on external fetches?`
    4. `How do Zero-Config WebAuthn Passkeys and Keyless Terraform WIF deployment work?`

---

## PACK B — Para tu Portfolio Personal (`flm33p.com`) y Adaptador de CV (`moderncv`)

### B.1 Ficha de Proyecto Flagship (para la colección `projects` de `flm33p.com`)

* **Título (ES / EN)**:
  - ES: `AI Web & Portfolio Engine — Plataforma Web Agéntica Multi-Cloud ($0/mes)`
  - EN: `AI Web & Portfolio Engine — Multi-Cloud Agentic Web Platform ($0/mo)`
* **Categoría**: `Cloud & AI Engineering`
* **Tags**: `Python 3.12`, `FastAPI`, `Astro + React`, `Flutter Web`, `Terraform`, `GCP`, `Cloudflare`, `FastMCP`, `DevSecOps`, `FinOps`
* **URLs**:
  - Repositorio: `https://github.com/flm33p/gcp-agentic-web-builder`
  - Web del Proyecto: `https://gcp-agentic-web-builder.flm33p.com`
  - Demo Interactiva Aislada: `https://builder.flm33p.com`
* **Resumen Ejecutivo (ES)**:
  > Plataforma multi-tenant que construí para centralizar y operar mis propias webs con IA sobre GCP y Cloudflare a **$0.00/mes** — y como laboratorio práctico en producción de arquitectura cloud, seguridad y observabilidad. Combina un panel privado en Flutter Web (Passkeys WebAuthn + consola SSE), un backend FastAPI + FastMCP con orquestación agéntica nativa en Python (`nh3`, parcheo quirúrgico), un motor público en Astro SSR + React Islands (9 temas WCAG AA, 12 fuentes `.woff2` autoalojadas, PDF `moderncv` en navegador) e infraestructura Terraform 100 % Keyless (WIF OIDC, 8 Service Accounts, Locust Chaos y Grafana Cloud).
* **Executive Summary (EN)**:
  > Self-hosted multi-tenant platform I built to centralize and run my own AI-powered websites at **$0.00/month** on GCP and Cloudflare—serving as a live production lab for cloud architecture, security, and observability. Combines a private Flutter Web studio (WebAuthn Passkeys + live SSE console), a FastAPI + FastMCP Python backend with a native 7-step SSE harness (`nh3` sanitization + surgical patching), an Astro SSR + React Islands public engine (9 WCAG AA themes, 12 self-hosted `.woff2` fonts, pure-browser `moderncv` PDF renderer), and 100% Keyless Terraform IaC (WIF OIDC, 8 least-privilege SAs, Locust Chaos, and Grafana Cloud).

---

### B.2 Banco de Evidencias Cuantificadas para tu CV RAG (`moderncv`)

```markdown
## Proyecto Destacado: AI Web & Portfolio Engine (gcp-agentic-web-builder)
Rol: Creador y Desarrollador Full-Stack / Cloud & AI Engineer (Proyecto Personal Open Source, MIT)
Repositorio: https://github.com/flm33p/gcp-agentic-web-builder

### Logros de Ingeniería por Especialidad (para adaptación a ofertas)

#### Cloud, FinOps & Terraform (GCP + Cloudflare)
- Diseñé y desplegué una arquitectura multi-cloud serverless en Terraform (7 módulos) operando a $0.00/mes mediante Cloud Run v2 (scale-to-zero, 4 servicios), Firestore Native + Vector Search (ahorrando ~$15/mes frente a Cloud SQL), Cloudflare Worker LB con `caches.default` + `stale-if-error` 24 h (ahorrando ~$18/mes frente a GCP External ALB) y Direct VPC Egress (ahorrando ~$15/mes frente a VPC Connector).
- Automatizé políticas de retención FinOps (Artifact Registry `keep_count=2`, TTL en colecciones Firestore, ciclo de vida GCS `<5 GB`, sincronización delta `ETag`/`SHA-256` y alerta temprana Billing `$2` vía Pub/Sub → Telegram).

#### Seguridad, IAM & DevSecOps
- Implementé arquitectura 100 % Keyless Zero-Bearer: 0 claves JSON de Service Account, 8 identidades con mínimo privilegio, Cloud Run cerrado (`roles/run.invoker`, 0 `allUsers`), GCS V4 Signed URLs vía `IAMCredentials:signBlob`, WIF OIDC fijado a `refs/heads/main` en GitHub Actions y servicio demo aislado en `demo-isolated-vpc`.
- Construí login WebAuthn Passkeys zero-config (`HKDF-SHA256` → `Ed25519`, validación CBOR estricta, cookie `__Host-awb_session` + CSRF header) y bóveda de secretos `AES-256-GCM` (`PBKDF2` 120k iteraciones) sin lectura en claro.
- Integré pipeline CI/CD paralelo con `Gitleaks`, `Ruff`, `Bandit` (0 hallazgos), `pip-audit`, `Trivy` (Docker + IaC), `Pytest` (211 tests), Astro/Deno y Flutter, además de 3 experimentos de Chaos Engineering en Locust (`HTTP 429` isolation, Circuit Breaker ante apagón local con `0 x 5xx`, alerta `500` → Telegram).

#### Ingeniería de IA, Agentes & RAG
- Desarrollé un motor agéntico nativo en Python 3.12 por SSE (7 pasos, lazy `SkillRegistry`, marcado delimitado 1-shot, saneo Rust `nh3`, validador determinista a 0 tokens con 1 reparación acotada, relevo `HANDOFF` y parcheo quirúrgico post-publicación).
- Diseñé un Gateway de Inferencia Dual aislando Control Plane y Data Plane: modelos de decisión (`gemini-decision-1`, Cloudflare `Clef`, `Jev`) con 0 tokens de salida para rúbricas calibradas, y Pool generativo (hasta 3 modelos round-robin con failover y caché `SHA-256`) + búsqueda vectorial Firestore aislada por `(site_id, section_id)` + ingesta autenticada de PDFs privados (`pypdf`) y Google Cloud Translation API v3.
- Implementé servidor FastMCP sobre `/mcp/sse` con herramientas operativas, puente Stdio OIDC e identidad dedicada `awb-mcp-client-sa`, más guardarraíles en 2 etapas y protección anti-SSRF.

#### Full-Stack & Contratos Tipados
- Mantuve paridad estricta 1:1 entre Backend Pydantic v2 (`backend/openapi.json`: 63 rutas, 72 operaciones, 176 esquemas), Admin Panel en Flutter Web (arquitectura MVVM + Obsidian Studio UI + proxy Node 22) y Motor Web Público en Astro 5 SSR + React 19 (9 temas WCAG AA, 18 efectos React Bits, 12 fuentes `.woff2` autoalojadas y renderizador `moderncv` PDF 100 % en cliente sin backend pesado).
```

---

## PACK C — Radar Editorial IA & Cloud (`ai-news.flm33p.com`)

> Esta configuración ya está codificada en la plantilla **«4. Radar Editorial IA & Cloud (Sync Diario)»** de `admin_panel/lib/domain/use_cases/plan_and_build_use_case.dart`.

### C.1 Parámetros Base
- **`site_id` / Subdominio**: `ai-news` (`ai-news.flm33p.com`)
- **Topología**: `hybrid_load_balanced`
- **Tema base**: `editorial` (temas seleccionables: `editorial`, `swiss`, `minimal`, `obsidian`), bilingüe `ES + EN`
- **3 Secciones Especiales**:
  1. **`sync-feeds` (`sync_sources`)**: intervalo `24h`, máx. `3` parches/día, con las 7 fuentes oficiales abajo.
  2. **`cat-news` (`catalog`)**: colección `ai_news` (`0` tokens en visita, filtrable por proveedor y categoría).
  3. **`rag-news` (`rag`)**: índice `rag_news` con `enable_url_fetch: true`, `enable_web_search: true` y `allowed_domains` sincronizados con las fuentes oficiales.

### C.2 Lista de las 7 Fuentes Oficiales Diarias y Dominios Permitidos en el RAG

| # | Proveedor | URL de Sincronización Diaria (`markdown.new`) | Dominio en `allowed_domains` |
| :-: | :--- | :--- | :--- |
| **1** | **Google Gemini** | `https://ai.google.dev/gemini-api/docs/changelog` | `ai.google.dev` |
| **2** | **Cloudflare AI** | `https://blog.cloudflare.com/tag/ai/` | `blog.cloudflare.com` |
| **3** | **Google Cloud AI** | `https://cloud.google.com/blog/products/ai-machine-learning` | `cloud.google.com` |
| **4** | **Hugging Face** | `https://huggingface.co/blog` | `huggingface.co` |
| **5** | **Anthropic** | `https://docs.anthropic.com/en/release-notes/overview` | `docs.anthropic.com`, `anthropic.com` |
| **6** | **OpenAI** | `https://openai.com/news/` | `openai.com` |
| **7** | **AWS Machine Learning** | `https://aws.amazon.com/blogs/machine-learning/` | `aws.amazon.com` |
| *+* | *Extra RAG (solo consulta)* | *(no hace sync diario)* | `github.blog` |
