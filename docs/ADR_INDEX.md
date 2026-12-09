# Índice Temático de Decisiones de Arquitectura (`ADR_INDEX.md`)

> [!NOTE]
> Este documento sintetiza los **63 Architecture Decision Records (ADR-001 a ADR-063)** registrados cronológicamente en [`PROGRESS.md`](PROGRESS.md), agrupados por dominio para facilitar la revisión técnica y la defensa en entrevistas de *System Design*.

---

## Bloque 1 — Arquitectura Base, Contratos OpenAPI y FinOps `$0/mes`
*ADRs de referencia: `ADR-001`, `ADR-002`, `ADR-005`, `ADR-008`, `ADR-009`, `ADR-013`, `ADR-016`, `ADR-021`, `ADR-056`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **Firestore Native + Vector Search** (`ADR-001`, `ADR-036`) | Cloud SQL PostgreSQL + `pgvector` (~\$15/mes fijos), Pinecone | Pierde `JOINs` relacionales complejos, pero ofrece `1 GiB` y `50k` lecturas/día gratis perpetuos; cada `site_id` encapsula sus subcolecciones autónomas. |
| **Cloudflare Worker LB + `caches.default`** (`ADR-016`, `ADR-021`, `ADR-058`) | GCP External ALB (~\$18/mes), Cloudflare LB add-on (\$5/mes), Cloudflare Pages estático | Límite gratuito de `100k req/día` (suficiente para portfolio y demo); se protege con `stale-if-error` 24 h y caché de borde normalizada por idioma. |
| **Flutter Web SPA solo para Admin (`studio.`) y Astro SSR + React para Webs Públicas** (`ADR-005`, `ADR-022`) | Unificar todo en Flutter Web o usar Next.js con Node pesado | Evita enviar ~2 MB de runtime Canvas/WASM a visitantes y buscadores; se mitiga la deriva de tipos Python↔Dart↔TS mediante generación determinista 1:1 desde `backend/openapi.json` (**62 rutas, 71 ops, 176 esquemas**). |
| **Direct VPC Egress para `builder.` Demo + Cloud Run `min=0`** (`ADR-016`, `ADR-038`) | Serverless VPC Connector (~\$15/mes), `min_instance_count=1` | Asume *cold start* de ~1–2 s tras inactividad, mitigado con imagen `python:3.12-slim` + `uv`, caché Edge y timeouts escalonados Worker/WebEngine/Backend. |

---

## Bloque 2 — Gateway de Inferencia Dual (System 1, System 2 y Evaluador)
*ADRs de referencia: `ADR-003`, `ADR-009`, `ADR-010`, `ADR-015`, `ADR-020`, `ADR-023`, `ADR-030`, `ADR-043`, `ADR-057`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **Inferencia Dual: System 1 (`gemini-decision-1` / `Clef` / Ollama `/v1/systemone` / `Jev`) + System 2** (`ADR-003`, `ADR-009`, `ADR-030`) | Usar un LLM generativo JSON para clasificaciones y semáforos | System 1 no redacta prosa abierta, pero evalúa `noul`/`choice`/`score` en ~50–200 ms con **0 tokens de salida facturados** y probabilidades calibradas; System 2 queda reservado a síntesis RAG y creación. |
| **Conexiones Nombradas por Rol sin Modelos por Defecto** (`ADR-023`, `ADR-036`) | Claves globales compartidas o defaults ocultos en `.env` | Obliga a configurar explícitamente conexiones en `Configuración`, pero garantiza aislamiento total entre `Creación`, `Webs/RAG` y `Decisiones` con fallo explícito `422` si falta configuración. |
| **Pool Multi-Modelo Web/RAG (hasta 3 conexiones)** (`ADR-057`) | Endpoint único sin failover horizontal en Data Plane | Añade rotación *round-robin*, *circuit breaker* y clave de caché `SHA-256` compartida para absorber límites de cuota gratuita sin caídas visibles al visitante. |
| **Rúbricas Guiadas por Rol (`component`/`alert`/`verdict`) + Submódulos Web Seguros** (`ADR-043`) | Preguntas planas sin pesos ni verificación en vivo | Permite calcular el *Score Global Ponderado* solo sobre `component`, mostrar alertas sin distorsionar la nota media y enriquecer con URL/búsqueda bajo protección anti-SSRF. |

---

## Bloque 3 — Harness Agéntico v3/v4, Diseño Visual (`--awb-*`) e Iteración Quirúrgica
*ADRs de referencia: `ADR-026`, `ADR-027`, `ADR-028`, `ADR-031`, `ADR-039`, `ADR-040`, `ADR-045`, `ADR-047`, `ADR-048`, `ADR-050b`, `ADR-052`, `ADR-053`, `ADR-054`, `ADR-057`, `ADR-060`, `ADR-063`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **Harness Nativo en Python (7 pasos SSE + `SkillRegistry` + `HANDOFF`)** (`ADR-024`, `ADR-026`, `ADR-031`, `ADR-050b`) | LangChain / frameworks agénticos pesados | Control exacto del presupuesto, streaming sin buffering (`1800s` + auto-relevo `HANDOFF`), 0 dependencias superfluas y `<512 MiB` RAM en Cloud Run. |
| **Paso 3 1-Shot con Marcadores `<!-- AWB_BLOCK -->` + Iteración Quirúrgica `<!-- AWB_PATCH -->`** (`ADR-048`, `ADR-053`) | Envolver HTML/CSS completo en JSON gigante o dividir en múltiples lotes de diseño | Evita errores de escape JSON y pérdida de coherencia global en modelos *thinking*, permitiendo iterar bloques individuales sin regenerar ni retraducir toda la web. |
| **9 Temas WCAG AA `--awb-*` + Importador `DESIGN.md` + 18 React Bits + 12 Fuentes `.woff2`** (`ADR-027`, `ADR-043`, `ADR-050a`, `ADR-057`) | Plantillas fijas o carga de fuentes externas desde Google Fonts | Privacidad total sin peticiones a terceros (`fonts.googleapis.com` eliminado) y libertad visual dentro de reglas contrastadas (`>=4.5:1`) y saneadas con `nh3`. |
| **Catálogo con Generación IA en Lote y Propuesta de Nuevas Fichas** (`ADR-039`, `ADR-060`) | Catálogos estrictamente manuales o regeneración completa | Vista previa `dry_run` (`Antes → Después`), deduplicación por título y clasificación de categorías cerradas con System 1. |

---

## Bloque 4 — Ingesta RAG, `ETag`/`SHA-256`, `pypdf` y PDF `moderncv` en Cliente
*ADRs de referencia: `ADR-012`, `ADR-029`, `ADR-044`, `ADR-053`, `ADR-061`, `ADR-062`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **Detección en Dos Etapas (`ETag`/`304` + `SHA-256` por Chunk) + Parcheo Quirúrgico** (`ADR-012`, `ADR-029`) | Re-indexación periódica completa o cron por cada sitio | Un único Cloud Scheduler cada 6h evita llamadas LLM/embeddings cuando no hay cambios reales en el contenido limpio. |
| **Google Cloud Translation API v3 Free Tier (500k chars/mes)** (`ADR-053`) | Traducir todo el HTML secundario con el LLM generativo | Reduce drásticamente latencia y tokens de salida al traducir layout y catálogo protegiendo etiquetas técnicas (`<svg>`, `<style>`, `<code>`), con fallback LLM en local. |
| **Ingesta Autenticada de PDFs Privados en GCS + `pypdf`** (`ADR-062`) | Hacer público el bucket GCS o usar solo descompresor `zlib` artesanal | Mantiene `public_access_prevention = "enforced"` y soporta fuentes CID/ToUnicode habituales en CVs reales mediante descarga OAuth2 (`?alt=media`). |
| **Compilador `moderncv` PDF 100 % en Navegador (`latex-wasm.ts`)** (`ADR-061`) | Contenedor TeXLive en backend o depender de CDNs WASM externos inestables | Cero latencia de red externa y `0 MiB` de RAM extra en Cloud Run, conservando determinísticamente el preámbulo de la plantilla base del usuario. |

---

## Bloque 5 — Seguridad Zero-Bearer, Passkeys WebAuthn, Bóveda y Guardarraíles IA
*ADRs de referencia: `ADR-014`, `ADR-019`, `ADR-024`, `ADR-032`, `ADR-033`, `ADR-035`, `ADR-046`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **Zero-Bearer IAM (`roles/run.invoker`, sin `allUsers`) + `awb-mcp-client-sa`** (`ADR-032`, `ADR-033`, `ADR-035`) | Token Bearer estático `MCP_ADMIN_TOKEN` compartido | Requiere proxy same-origin en `studio.` y `web_engine`, pero elimina por completo credenciales estáticas y aísla el acceso MCP externo únicamente a `/mcp/`. |
| **Passkeys WebAuthn Zero-Config (`HKDF-SHA256` → `Ed25519`)** (`ADR-046`) | Gestionar pares de claves en Secret Manager por despliegue o depender solo de OAuth | Se integra directo sobre `SECRET_VAULT_KEY`, con verificación CBOR estricta, consumo atómico de retos en Firestore y cookie `__Host-awb_session`. |
| **Bóveda `AES-256-GCM` sin Lectura en Claro + Guardarraíles `<allowed_task>` + Anti-SSRF** (`ADR-014`, `ADR-024`, `ADR-036`, `ADR-043`) | Variables de entorno planas o llamadas directas sin filtro al LLM/URLs | Protege claves en reposo con `expire_at`, bloquea exfiltración de prompts/tokens (`scrub_output`) e impide acceso SSRF a IPs internas o servidor de metadatos GCP. |

---

## Bloque 6 — Infraestructura Terraform, Edge Cloudflare y CI/CD Keyless
*ADRs de referencia: `ADR-016`, `ADR-017`, `ADR-019`, `ADR-025`, `ADR-038`, `ADR-058`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **7 Módulos Terraform Modulares + Imagen Única `admin-panel`** (`ADR-016`, `ADR-038`) | Infraestructura manual en consola o dos builds Docker de Flutter | Una única imagen Docker determina `private` vs `demo_isolated` en runtime (`GET /auth/config`), y `DELETE_PROTECTION_ENABLED` + TTL protegen datos y cuotas. |
| **CI/CD Keyless WIF OIDC fijado a `refs/heads/main` + Escaneos Paralelos** (`ADR-017`, `ADR-025`, `ADR-038`) | Claves JSON de Service Account en GitHub Secrets | Despliegue selectivo por rutas modificadas con caché Buildx `type=gha` y validación obligatoria de `Gitleaks`, `Bandit`, `Ruff`, `pip-audit` y `Trivy`. |

---

## Bloque 7 — Observabilidad Híbrida y Chaos Engineering
*ADRs de referencia: `ADR-018`, `ADR-050a`, `ADR-057`, `ADR-058`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **Grafana Cloud Free Tier + Telemetría Cookieless HMAC + Pub/Sub DLQ** (`ADR-050a`, `ADR-057`, `ADR-058`) | Servidores propios de métricas/logs o cookies de analítica de terceros | Retención de detalles en Firestore acotada a 30 días (TTL) y contadores RAM aclarados en `Monitor`; agrega Uptime Check `/healthz` y Cloud Function opcional `awb-telegram-alerts`. |
| **Suite Chaos (`/chaos`) con Locust Aislado y Runner Dual** (`ADR-018`) | Instalar `locust` en `/backend` o probar solo manualmente | Valida de forma determinista (`--mode inprocess`) y real (`--mode live`) el aislamiento `HTTP 429`, apertura de Circuit Breaker y alerta `500` a Telegram. |

---

## Bloque 8 — Hardening P0/P1, Auditorías de Limpieza y Resiliencia en Producción
*ADRs de referencia: `ADR-034`, `ADR-035`, `ADR-036`, `ADR-037`, `ADR-038`, `ADR-041`, `ADR-042`, `ADR-049`, `ADR-051`, `ADR-052`, `ADR-055`, `ADR-056`, `ADR-059`*

| Decisión | Alternativas Descartadas | Trade-off y Mitigación |
| :--- | :--- | :--- |
| **Hardening Integral de Contratos, Firestore REST v1 y Streaming HTTP** (`ADR-035..037`, `ADR-041`, `ADR-054`, `ADR-055`) | Manejo permisivo de errores o rutas de documento irregulares | Rutas Firestore estrictas de 5/6 segmentos (`items/{item_id}`), `:commit` atómico acotado a `450` escrituras / `6 MB`, errores `503` saneados, `tenacity` limitado a errores transitorios y degradación explícita BYOK sin ocultar fallos multimodales. |
| **Auditoría de Limpieza Cross-Layer + Aviso Legal EU AI Act Restringido a IA** (`ADR-056`, `ADR-063`) | Mantener código legado o banners legales invasivos | Retirados duplicados (`openapi.json` raíz, generador Dart redundante, helpers muertos), añadido pie de página enriquecido en `web_engine` y modal legal mostrado exclusivamente bajo funciones especiales IA. |
