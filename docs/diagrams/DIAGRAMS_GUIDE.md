# Guía Técnica de Diagramas de Arquitectura

> **AI Web & Portfolio Engine (`v4 / ADR-066`)** · Cada diagrama visual de [`es/`](es/) (y su versión en inglés en [este directorio](.)) está diseñado para leerse en pocos segundos sin saturación de texto. Este documento reúne las notas de ingeniería, cifras exactas y decisiones detrás de cada lámina.

---

## Índice Visual

| # | Lámina | Enfoque Visual | Documento Técnico Asociado |
|---:|---|---|---|
| **1** | [Arquitectura Cloud Global](#1-arquitectura-cloud-global) | Flujo simplificado en 4 columnas (*Light*) | [ARCHITECTURE.md](../ARCHITECTURE.md) |
| **2** | [Inferencia Dual y Aislamiento de Planos](#2-inferencia-dual-y-aislamiento-de-planos) | Separación en dos mundos (*Light*) | [ARCHITECTURE.md](../ARCHITECTURE.md#2-separación-control-plane-vs-data-plane-e-inferencia-dual) |
| **3** | [Pipeline del Harness Agéntico](#3-pipeline-del-harness-agéntico) | 4 carriles secuenciales (*Light*) | [ARCHITECTURE.md](../ARCHITECTURE.md#3-harness-agéntico-nativo-v3v4-harnessservice) |
| **4** | [Seguridad Zero-Bearer y Modelo de Amenazas](#4-seguridad-zero-bearer-y-modelo-de-amenazas) | Matriz Amenaza → Escudo → Garantía (*Dark*) | [SECURITY_AND_THREAT_MODEL.md](../SECURITY_AND_THREAT_MODEL.md) |
| **5** | [Arquitectura FinOps \$0/mes](#5-arquitectura-finops-0mes) | Comparativa `VS` y barras de ahorro (*Light*) | [FINOPS_COST_ANALYSIS.md](../FINOPS_COST_ANALYSIS.md) |
| **6** | [DevSecOps, Chaos Engineering y Observabilidad](#6-devsecops-chaos-engineering-y-observabilidad) | CI/CD lineal + 3 pruebas Chaos (*Dark*) | [DEPLOYMENT.md](../DEPLOYMENT.md#paso-7--observabilidad-híbrida-0mes-grafana-cloud-free-tier--monitor) · [ADR_INDEX.md](../ADR_INDEX.md) |

> Regenerar y validar los 12 SVG (6 EN + 6 ES · `XML`, límites, no-solape, no-cruces y ajuste tipográfico):
> `python scripts/generate_diagrams.py --verify`

---

## 1. Arquitectura Cloud Global

![Arquitectura Multi-Cloud $0/mes](es/01-system-overview-cloud.svg)

**Lectura visual:** Flujo horizontal limpio de izquierda a derecha en cuatro columnas (`01 Entrada` → `02 Edge` → `03 Cloud Run min=0` → `04 Datos e IA`) sin cruces de flechas. Los `README` principales embeben además la infografía editorial generada con Google Flow / Nano Banana 3 ([`01-system-overview-cloud-hero.jpg`](es/01-system-overview-cloud-hero.jpg) en ES y [`01-system-overview-cloud-hero.jpg`](01-system-overview-cloud-hero.jpg) en EN).

### Puntos clave de ingeniería

* **Topología Multi-Cloud \$0/mes:** Cuatro servicios **Cloud Run v2** (`min_instance_count = 0`, `cpu_throttling = true`) detrás de un **Cloudflare Worker Load Balancer** que reemplaza un GCP External ALB (~\$18/mes) manteniendo hasta **100.000 peticiones/día gratuitas**.
* **Caché Edge y Failover de 24 horas:** `caches.default` normaliza claves diferenciadas por idioma (`ES`/`EN`) y sirve respaldo automático `stale-if-error` hasta **24 h** si el origen está en *cold-start* o devuelve `5xx`.
* **Malla Privada Zero-Bearer IAM:** `awb-backend` rechaza tráfico anónimo (`no allUsers`). Solo las identidades autorizadas con `roles/run.invoker` y cabecera verificada `X-AWB-Origin-Verify` desde el borde pueden invocar el plano de aplicación.
* **Demo Pública Aislada (0 Roles):** `builder.flm33p.com` corre con una Service Account sin permisos (`awb-demo-panel-sa`) conectada a una VPC con *Direct VPC Egress* y regla `deny-all` en salida, sin acceso a secretos ni a Firestore.
* **Datos Privados y Sincronización Programada:** El bucket privado de **Cloud Storage** firma URLs GET/PUT mediante `IAM signBlob` (sin claves JSON estáticas). **Cloud Scheduler** dispara sincronizaciones incrementales cada **6 horas** verificando `ETag` + `SHA-256`.

---

## 2. Inferencia Dual y Aislamiento de Planos

![Dual Inference y Aislamiento de Planos](es/02-control-vs-data-plane-inference.svg)

**Lectura visual:** Arquitectura dividida en dos mundos separados por una barrera estricta de claves y cuotas. A la izquierda opera exclusivamente el administrador autenticado; un único flujo de solo lectura entrega el `SiteSpec` validado hacia la derecha, donde los visitantes se enrutan a cuatro motores especializados según carga y latencia.

### Puntos clave de ingeniería

* **Aislamiento Estricto de Cuotas y Secretos:** El tráfico público de visitantes jamás puede invocar herramientas del *Control Plane*, consumir claves de generación administrativa ni descifrar registros de la bóveda (`AES-256-GCM`).
* **Motor Base de Datos (0 Tokens):** Los catálogos y vitrinas (`CatalogIsland`) consultan directamente **Firestore Native** con filtros y búsqueda sin gastar tokens de inferencia en tiempo de visita.
* **System 1 de Decisión Rápida (0 Tokens de Salida):** Evalúa rúbricas cerradas (`noul`, `choice`, `score`), comparadores A/B y el guardarrail `<allowed_task>` en **~50–200 ms** usando **Gemini Decisions API** (`gemini-decision-1`), Cloudflare `@cf/cloudflare/clef-flash`, Jev o `/v1/systemone` en Ollama local.
* **System 2 Pool Multi-Modelo (RAG Aislado por Sección):** Los asistentes conversacionales aplican *round-robin* sobre un pool configurable de hasta **3 modelos**, con *circuit breaker* ante fallos y caché compartida **SHA-256** (LRU/TTL) sobre fragmentos vectoriales (`768d`) de **Firestore Vector Search**.
* **Compilación PDF en el Navegador (\$0 Servidor):** Los currículums `moderncv` en LaTeX se renderizan íntegramente en cliente (`web_engine/src/lib/latex-wasm.ts`) con fuentes Type1, evitando mantener contenedores pesados de TeXLive en backend.
* **Escudos Activos en Tiempo de Ejecución:** Cada entrada de visitante pasa por validación de alcance `<allowed_task>`, limpieza de salida (`scrub_output()`), saneador HTML5 en Rust (`nh3`), bloqueador anti-SSRF sobre IPs privadas y *rate-limiting* por IP.

---

## 3. Pipeline del Harness Agéntico

![Pipeline del Harness Agéntico](es/03-agentic-harness-v4-pipeline.svg)

**Lectura visual:** Cuatro carriles horizontales secuenciales (`PHASE 01` a `PHASE 04`) que eliminan cruces de dependencias: cada fase progresa estrictamente de izquierda a derecha y entrega un estado validado a la siguiente. La franja inferior resume las capacidades seguras tras la publicación.

### Puntos clave de ingeniería

* **Context Slicing y `SkillRegistry` Bajo Demanda:** En lugar de inflar el prompt del sistema con todas las reglas, el *harness* inyecta únicamente la skill necesaria (`--awb-*`) en cada paso, reduciendo ruido de contexto y coste de entrada.
* **Generación 1-Shot Delimitada e i18n sin LLM:** La estructura base de la página en idioma principal se genera en **una única pasada** marcada con `<!-- AWB_BLOCK -->`, y la traducción `ES`/`EN` delega en **Google Cloud Translation v3** (capa gratuita de 500k caracteres/mes).
* **Verificación Determinista a 0 Tokens (`nh3` + WCAG AA):** Antes de permitir reparación alguna con IA, Python verifica estructura de `special_slot`s, contraste **WCAG AA (>=4.5:1)** y saneamiento estricto HTML5 mediante el crate Rust `nh3`. Si detecta incidencias, ejecuta como máximo **1 reparación acotada** sobre el fragmento afectado.
* **Resiliencia SSE y Relevo (`HANDOFF`):** El panel recibe progreso en tiempo real vía *Server-Sent Events* con latidos cada **15 segundos**, telemetría de rendimiento (`tok/s`) y guardado continuo de *checkpoints* para no perder avances ni sobrescribir el sitio publicado ante errores.
* **Iteración Quirúrgica e Historial:** Los cambios posteriores se aplican por bloque (`<!-- AWB_PATCH -->`), los ajustes de diseño o visibilidad corren a **0 tokens** y **Firestore** conserva un historial de hasta **10 versiones** con *rollback* inmediato.

---

## 4. Seguridad Zero-Bearer y Modelo de Amenazas

![Seguridad Zero-Bearer y Fronteras de Confianza](es/04-zero-bearer-security-threat-model.svg)

**Lectura visual:** Matriz horizontal de cuatro filas independientes: cada vector de ataque (izquierda) queda neutralizado por un control técnico concreto (centro) con una garantía verificable (derecha).

### Puntos clave de ingeniería

* **Zero-Bearer Cloud Run IAM:** No existe ningún token estático compartible tipo `MCP_ADMIN_TOKEN`. Tanto la comunicación Proxy→Backend como CLI/IDE→MCP exige **Google OIDC ID Tokens** validados *fail-closed* por audiencia y cuenta autorizada.
* **Passkeys Hardware Zero-Config (WebAuthn Ed25519):** El administrador en `studio.flm33p.com` se autentica mediante criptografía derivada (`HKDF-SHA256 -> Ed25519`) sin base de datos de contraseñas, verificación CBOR estricta (`UP+UV+AT`), retos atómicos en Firestore y cookie `__Host-awb_session`.
* **8 Service Accounts con Mínimo Privilegio (0 Claves JSON):** Cada componente posee su propia cuenta de servicio; por ejemplo, `awb-mcp-client-sa` tiene 0 roles de proyecto y recibe `HTTP 401` si intenta acceder a rutas administrativas REST, mientras `awb-demo-panel-sa` opera sin rol alguno en subred aislada.
* **Bóveda Criptográfica `AES-256-GCM`:** Las credenciales introducidas por el usuario se cifran con *nonce* aleatorio de 96 bits, *Additional Authenticated Data (AAD)* vinculada al propietario, expiración TTL automática (`expire_at`) y borrado físico real. El backend nunca devuelve texto plano ni máscaras parciales.
* **Protecciones Web, Prompting y Anti-SSRF:** Aislamiento de contexto externo mediante etiquetas XML, filtro previo System 1 contra abuso, cabeceras estrictas CSP/HSTS y bloqueo estricto de rangos privados/metadatos GCP (`169.254.169.254`) en la descarga de contexto remoto y PDFs con `pypdf`.

---

## 5. Arquitectura FinOps \$0/mes

![Comparativa FinOps: Stack Convencional vs AWB $0/mes](es/05-finops-0-dollar-architecture.svg)

**Lectura visual:** Comparativa directa `VS` capa por capa entre un despliegue Cloud convencional (~\$75–\$110/mes de base) y las sustituciones técnicas aplicadas en **AI Web & Portfolio Engine** para sostener **\$0.00/mes** en reposo y bajo tráfico de portfolio.

### Puntos clave de ingeniería

* **Base de Datos y Vectores (-\$25/mes aprox.):** Sustitución de Cloud SQL + instancia vectorial dedicada por **Firestore Native** (**1 GiB** de almacenamiento y **50.000 lecturas/día** en capa gratuita perpetua) con búsqueda vectorial nativa.
* **Balanceador Global y Caché (-\$18/mes aprox.):** **Cloudflare Worker LB** + `caches.default` sustituye al GCP External HTTPS Load Balancer, absorbiendo picos y caídas con **24 h `stale-if-error`** dentro de las **100k peticiones/día gratuitas**.
* **Cómputo y Red Privada (-\$25/mes aprox.):** **Cloud Run v2 scale-to-zero** (`min=0`) más **Direct VPC Egress** sin máquinas puente *VPC Connector* ni NAT fijo ocioso.
* **Offload de PDF, Traducción e IA (-\$25+/mes):** Generación de CVs en navegador (0 CPU servidor), traducción ES/EN vía cuota gratuita de **Cloud Translation v3** (500k chars/mes), y clasificación/guardrails en **System 1** con **0 tokens de salida**.
* **Frenos Automáticos de Facturación:** Retención máxima de imágenes en Artifact Registry (`keep_count = 2`), purga automática de borradores a los **7 días**, caché de URLs firmadas GET (45 min), exclusión de bots en analíticas y alerta preventiva de presupuesto en **\$2 USD -> Telegram**.

---

## 6. DevSecOps, Chaos Engineering y Observabilidad

![DevSecOps CI/CD Keyless, Chaos Locust y Observabilidad](es/06-devsecops-ci-cd-and-chaos.svg)

**Lectura visual:** Dos bloques complementarios: arriba, el flujo lineal de integración y entrega continua sin secretos estáticos; abajo, la verificación práctica de resiliencia con tres experimentos **Locust** y el circuito de observabilidad SRE a coste cero.

### Puntos clave de ingeniería

* **CI/CD Keyless con Workload Identity Federation (OIDC):** GitHub Actions se autentica ante GCP sin archivos JSON descargados, con restricción estricta a `refs/heads/main`, validación automática de paridad **OpenAPI 3.1** (62 rutas, 71 operaciones y 176 esquemas hacia Dart y TypeScript) y caché incremental Docker Buildx por ruta.
* **Contenedores Ligeros y Puertas de Seguridad:** Escaneo en paralelo con **Gitleaks**, **Bandit**, **Ruff**, **pip-audit** y **Trivy** (Dockerfiles + Terraform). Herramientas pesadas de desarrollo (`pip-audit`, `locust`) permanecen fuera de la imagen de producción (<512 MiB de RAM).
* **3 Experimentos Chaos Automatizados con Locust:**
  1. **Traffic Flood:** valida que el edge cache y el *rate-limiting* cortan ráfagas con `HTTP 429` sin tirar instancias.
  2. **Local AI Blackout:** fuerza la caída de Ollama local y verifica el *circuit-breaker* hacia el pool cloud con **0 errores `5xx`**.
  3. **Injected Server Fault:** provoca un fallo `500` controlado para validar el registro estructurado y la notificación inmediata a Telegram.
* **Observabilidad \$0/mes (Grafana Cloud + Telegram):** Telemetría *cookieless* con hash HMAC rotado sin almacenar PII, lectura externa mediante `awb-grafana-ro-sa` dentro de la capa gratuita de **Grafana Cloud** (**10k series / 50 GB**) e interruptores de alertas configurables desde la pestaña *Monitor*.
