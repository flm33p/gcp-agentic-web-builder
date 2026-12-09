# PRD, Diseño Técnico y Plan de Ejecución — Generador Agéntico de Webs con IA (Flutter Web Admin + GCP + Astro/React)

> [!NOTE]
> Este es el **PRD fundacional del proyecto** (Fases 1–4 y evolución v3, archivado como referencia histórica). Para la arquitectura técnica vigente tras los endurecimientos y mejoras posteriores (v4 / **ADR-063+**), consulta [`docs/ARCHITECTURE.md`](../ARCHITECTURE.md), [`docs/DEPLOYMENT.md`](../DEPLOYMENT.md), [`docs/SECURITY_AND_THREAT_MODEL.md`](../SECURITY_AND_THREAT_MODEL.md), [`docs/FINOPS_COST_ANALYSIS.md`](../FINOPS_COST_ANALYSIS.md) y [`docs/ADR_INDEX.md`](../ADR_INDEX.md).

> [!IMPORTANT]
> Este documento consolida **todas las secciones, tablas y los 7 diagramas de arquitectura** en un único documento maestro sin omitir ningún detalle de las iteraciones anteriores:
> 1. **PRD y los 4 Casos de Uso Generados al Final** (Portfolio + CV, Repo de GitHub con imágenes/vídeos, Comparador con `Gemini Decisions API` / `Clef` / `Jev` y Radar de Noticias IA).
> 2. **Arquitectura Cloud General en GCP (100% Free Tier) + Cloudflare**, incluyendo el flujo de subida multimedia (*Signed URLs*) y el detector de cambios serverless (`ETag` + `SHA-256`).
> 3. **Flujo Agéntico `/plan` en Flutter Web, Separación Estricta de Inferencia** (**Plano de Control Admin** vs. **Plano de Datos de Visitantes** con **Modelos de Decisión `Gemini Decisions (gemini-decision-1)` / `Clef` / `Jev`** y **Modelos Generativos RAG `Gemini`/`Vertex`/`Local`**) y **Servidor MCP (`FastMCP` sobre SSE)**.
> 4. **Defensa Técnica ("Cloud Council")** con todos los componentes, alternativas descartadas y puntos flojos.
> 5. **Triángulo Funcionalidad – Seguridad – Usabilidad** y mecanismos de **Optimización de Costes ($0/mes)**.
> 6. **DevSecOps, Git, CI/CD, Terraform y Chaos Engineering con Locust**.
> 7. **Plan de Ejecución en 4 Fases** empezando por el prototipo en Docker.

---

## 1. Product Requirements Document (PRD)

### 1.1 ¿Qué problema empresarial y técnico resuelve?
Crear y mantener múltiples webs (portfolios técnicos, *landing pages* de repositorios Open Source con vídeos e imágenes, micro-herramientas comparadoras o portales de noticias actualizados) requiere programar, diseñar, decidir la base de datos y desplegar cada sitio por separado. Además, los generadores web con IA convencionales:
* **Usan un único LLM generativo lento y caro para todo**, incluso para tareas de evaluación o clasificación cerrada donde un **Modelo de Decisión (`Gemini Decisions API` con `gemini-decision-1` / `Clef` / `Jev`)** es 10 veces más rápido, determinista y no factura tokens de salida.
* **No diseñan la arquitectura de datos**: generan HTML estático sin distinguir qué secciones necesitan una **Base de Datos estructurada** (ej. grid filtrable de proyectos), cuáles requieren **Búsqueda Vectorial (RAG)** y cuáles son archivos multimedia.
* **Mezclan las cuotas de administración con el tráfico público**, exponiendo la factura a picos de visitas.

**Solución propuesta**: Un **Estudio y Harness Agéntico de Generación Web autoalojado en Google Cloud Platform (GCP) en capa gratuita ($0/mes)** gobernado desde un **Panel de Control privado en Flutter Web (solo web por ahora)** (con notificaciones en **Telegram**). Para cada proyecto web:
1. El administrador aporta **contexto heterogéneo** (URLs de repositorios de GitHub, PDFs/CV, documentos `.txt`/`.md`, URLs externas) y **multimedia (imágenes y vídeos)**.
2. Un **Agente Planeador (estilo `/plan`)** analiza el contexto y propone la arquitectura del sitio (**secciones visuales, qué partes usan colecciones de Base de Datos, qué partes usan RAG y qué motor de inferencia exacto usa cada widget**), permitiendo al administrador ajustarlo manualmente en Flutter Web antes de construir.
3. El motor genera la web en **Astro + React + Tailwind** (combinando bloques libres HTML5/CSS saneados con `nh3`, *Design Tokens* modulares `--awb-*` con 8 presets e importador `DESIGN.md`, *slots* interactivos especiales y modo **Sandbox `iframe`** opcional), la publica al instante bajo su propio **subdominio o ruta** (`*.tudominio.com`) en múltiples idiomas (**ES/EN**) y permite **exportar el código fuente (`.zip`)**.

### 1.2 Cómo un Motor 100% Genérico soporta los 4 Casos de Uso (Generados al Final)
Ningún caso de uso está "hardcodeado" en la plataforma. En la **Fase Final**, usaremos nuestro propio **Panel de Control en Flutter Web** para generar estos 4 sitios reales:

| Sitio Generado con la App | Fuentes de Contexto y Multimedia desde Flutter | Arquitectura propuesta por el `/plan` (BD + Motor IA de Visitantes) | Valor Demostrable para el Reclutador |
| :--- | :--- | :--- | :--- |
| **1. Tu Portfolio Profesional (Principal)** | API de GitHub (tus repos), PDF exportado de LinkedIn/CV, textos `.md`, imágenes y vídeos de tus proyectos. | • **Base de Datos**: Colección `projects` en Firestore para filtrar proyectos por tecnología.<br>• **Motor Generativo RAG (`Gemini` / `Vertex` / `Local`)**: El visitante pega una oferta laboral y descarga tu **CV en PDF adaptado** a esa oferta (ES/EN). | Demuestra arquitectura híbrida (BD + RAG documental), generación de PDFs a medida e i18n. |
| **2. Landing Page de un Repo de GitHub** | URL del repositorio de GitHub (`README`, árbol de ficheros, *releases*) + **imágenes y vídeos demostrativos** subidos a Cloud Storage. | • **Multimedia CDN**: Galería de vídeo/imagen servida desde Cloud Storage + Cloudflare.<br>• **Motor RAG / Cron**: Sincronización de nuevas *releases* y buscador técnico sobre la documentación del repo. | Demuestra ingesta automática desde GitHub y entrega multimedia optimizada. |
| **3. Comparador de Portátiles** | Documento de criterios/rúbricas técnicas (qué CPU/RAM/GPU es fuerte o floja según el uso) + especificaciones. | • **Motor de Decisión "System 1" (`Gemini Decisions` [`gemini-decision-1`] / `Clef` / `Jev`)**: Dado un portátil, evalúa en paralelo hasta 1.000 preguntas tipadas (`score`, `choice`, `noul`) en una sola pasada (~50–200 ms, **0 tokens de salida**) devolviendo **semáforo (🟢 Fuerte / 🟠 Medio / 🔴 Flojo)** con probabilidades calibradas. | Demuestra dominio de modelos de decisión (`gemini-decision-1`, `Clef` en Workers AI / `Jev`) frente a LLMs tradicionales. |
| **4. Portal de Novedades IA** | 2 o 3 URLs de medios/blogs de IA convertidas a Markdown limpio (`markdown.new`). | • **Motor Batch Programado (`Cloud Scheduler` + `ETag`/`SHA-256`)**: Revisa una vez al día si las webs cambiaron, resume las novedades e inserta tarjetas en la colección `news` de Firestore (coste 0 por visita). | Demuestra scraping serverless eficiente, deduplicación por hash y automatización. |

### 1.3 Requisitos Funcionales y No Funcionales Clave
* **Panel de Control Admin en Flutter Web (`/admin_panel`)**: Aplicación web privada (SPA compilada con `flutter build web`, solo web por ahora) protegida con autenticación OAuth (Firebase Auth / Google Identity). 100% privada para el administrador; su funcionamiento se muestra a reclutadores mediante los vídeos explicativos y diagramas alojados en el portfolio.
* **Notificaciones vía Telegram**: Bot unidireccional para alertas operativas en tiempo real (errores 500, alertas de presupuesto/tráfico, fin de generación de una web, cambios detectados en fuentes programadas o descargas de CV).
* **Selector de Estilo (Design Tokens `--awb-*` + `DESIGN.md`) + HTML/CSS Híbrido + Sandbox**: Cambio instantáneo entre 8 temas visuales (*Minimal*, *Terminal*, *Bento*, *Brutalist*, *Obsidian*, *Editorial*, *Swiss*, *Nordic*) e importación de `DESIGN.md`/CSS propio sin tokens LLM sobre componentes `Astro + React (shadcn/ui)`, más bloques HTML5/CSS libres saneados con `nh3` e islas `iframe` aisladas.
* **Multi-idioma (ES / EN)**: Diccionarios i18n en Astro + traducción asistida por IA de los bloques JSON y del CV adaptado.
* **Servidor MCP (Model Context Protocol)**: El backend expone herramientas vía `FastMCP` para consultar el RAG, revisar el estado de los sitios o disparar actualizaciones desde clientes MCP externos (`Claude Desktop`, `OpenCode`, `Cursor`).
* **Licencia**: `MIT License` para el código fuente (manteniendo tus datos personales y prompts propios separados en archivos de configuración privados).

---

## 2. Diseño Técnico y Arquitectura Cloud General (Flutter + GCP + Cloudflare)

### 2.1 Diagrama 1: Arquitectura General Cloud (Vista de Infraestructura)

```mermaid
flowchart TD
    subgraph Admin_Client["📱 Cliente Admin (Tú)"]
        Flutter["💙 Panel de Control en Flutter Web\n(Solo Web por ahora / SPA Privada)\n• Estudio Unificado 1-Paso + Harness SSE\n• Subida de Imágenes/Vídeos\n• Secciones Especiales (0..N) y Motores\n• Sistema de Diseño (--awb-* / DESIGN.md)"]
    end

    subgraph Public["🌍 Visitantes & Edge (Cloudflare Free Tier)"]
        Visitor["👤 Visitante / Reclutador"]
        CF["☁️ Cloudflare DNS (*.tudominio.com) + WAF + CDN"]
        CW_AI["🎯 Cloudflare Workers AI\n(Modelo de Decisión Clef / Clef-flash)"]
    end

    subgraph Web_Engine["⚡ Motor Web Público (Astro + React)"]
        Astro["🌐 Servidor/Generador Multisitio Astro + React\n• Renderiza cualquier web generada por subdominio\n• Islas React para widgets IA y filtros BD\n• Exporta proyectos estáticos (.zip / Cloudflare Pages)"]
    end

    subgraph GCP["☁️ Google Cloud Platform (100% Free Tier / Serverless)"]
        CR["🚀 Cloud Run: Backend FastAPI + FastMCP\n• Gateway Control Plane (Admin)\n• Gateway Data Plane (Webs)\nEscala 0 -> N instancias (Multizona)"]
        FS[("🔥 Firestore\n• SiteBlueprint y SiteSpec\n• Colecciones Dinámicas (ej. projects, news)\n• Vectores RAG por Proyecto (find_nearest)")]
        GCS[("🪣 Cloud Storage\n• Imágenes y Vídeos de las webs\n• PDFs / CVs y Paquetes .zip Exportados")]
        SM["🔑 Secret Manager\nClaves API y Tokens"]
        CS["⏰ Cloud Scheduler\n1 Cron Diario (Check Updates)"]
        CM["📊 Cloud Logging & Monitoring\nMétricas y Alertas"]
    end

    subgraph AI_Providers["🧠 Proveedores de IA Conectados"]
        LocalAI["🏠 IA Local (Ollama / vLLM)\nvía Cloudflare Zero Trust Tunnel"]
        Gemini["✨ Google AI Studio (Free Tier)\no Vertex AI (Créditos iniciales GCP)"]
        GeminiDec["🎯 Gemini Decisions API\n(gemini-decision-1 · 0 output tokens)"]
        JevAPI["🎯 Jev API (TypeSafe AI)\no Clef en Workers AI"]
        BYOK["🔐 BYOK (OpenRouter / Claude / OpenAI)\nClave en Panel o del Visitante"]
    end

    subgraph External["🔗 Fuentes & Notificaciones"]
        Sources["GitHub API / markdown.new / PDFs"]
        TG["✈️ Telegram Bot API (Notificaciones)"]
    end

    Flutter -->|OAuth JWT + API REST| CR
    Flutter -->|Subida directa con Signed URL| GCS
    Visitor --> CF --> Astro
    Astro -->|Lee SiteSpec/BD y ejecuta Acciones IA| CR
    Astro -->|Carga imágenes y vídeos vía CDN| GCS
    CS -->|Trigger diario| CR
    CR --> FS
    CR --> GCS
    CR --> SM
    CR --> CM
    CR -->|Inferencia Local| LocalAI
    CR -->|Generativo + Embeddings| Gemini
    CR -->|Decisiones System 1 noul/choice/score| GeminiDec
    CR -->|Modelos de Decisión| JevAPI
    CR -->|Modelos de Decisión Gratis| CW_AI
    CR -->|Claves externas| BYOK
    CR --> Sources
    CR -->|Alertas y fin de generación| TG
    CM -->|Webhook Alerta| TG
```

### 2.2 Diagrama 2: Flujo de Subida de Imágenes y Vídeos (`Signed URLs`) desde Flutter
Para evitar el límite de 32 MB por petición HTTP de Cloud Run y no gastar CPU del backend transfiriendo vídeos pesados, la subida multimedia utiliza URLs firmadas directamente contra Cloud Storage:

```mermaid
sequenceDiagram
    autonumber
    participant FL as 📱 Panel Admin (Flutter)
    participant API as 🚀 FastAPI (Cloud Run)
    participant GCS as 🪣 Cloud Storage (Bucket)
    participant CDN as ☁️ Cloudflare CDN

    FL->>API: 1. Solicita subir multimedia (ej. 2 vídeos demo .mp4 y 4 capturas .webp)
    API->>API: 2. Valida permisos Admin (JWT) y tipo/tamaño MIME
    API-->>FL: 3. Devuelve Signed URLs temporales (PUT directo válido por 15 min)
    FL->>GCS: 4. Sube vídeos e imágenes directamente al Bucket (0 carga en Cloud Run)
    FL->>API: 5. Confirma subida y asocia URLs de activos al proyecto web
    Note over GCS,CDN: Al publicarse la web, los vídeos e imágenes se sirven cacheados vía Cloudflare CDN
```

### 2.3 Diagrama 3: ¿Cómo saber si una web o repo se ha actualizado sin disparar costes? (RAG Serverless)
Mecanismo de detección de cambios en dos etapas (`HTTP ETag/Last-Modified` + `Hash SHA-256` por bloque de Markdown limpio) ejecutado bajo demanda desde Flutter o por el cron diario de `Cloud Scheduler`:

```mermaid
sequenceDiagram
    autonumber
    participant S as ⏰ Cloud Scheduler / Admin Flutter
    participant API as 🚀 FastAPI (Cloud Run)
    participant MD as 🔗 markdown.new / GitHub API
    participant FS as 🔥 Firestore (DB + Vectores)
    participant AI as 🧠 Embeddings / Gemini Flash
    participant TG as ✈️ Telegram Bot

    S->>API: 1. Solicita comprobar actualización de fuente (URL o Repo GitHub)
    API->>MD: 2. Petición ligera HEAD / Condicional (If-None-Match: ETag)
    alt Sin cambios en cabeceras (HTTP 304 Not Modified)
        API-->>S: Fuente intacta (Coste: 0 llamadas IA, 0 escrituras BD)
    else Cabecera cambió o no existe
        API->>MD: 3. Descarga contenido limpio vía markdown.new / API GitHub
        API->>API: 4. Limpia ruido dinámico y calcula hash SHA-256 por sección/chunk
        API->>FS: 5. Compara hashes SHA-256 con los almacenados en Firestore
        alt Todos los hashes coinciden (solo cambiaron anuncios o timestamps)
            API-->>S: Contenido real idéntico (Se omite re-indexado)
        else Hay fragmentos nuevos o modificados
            API->>AI: 6. Calcula Embeddings/Resumen SOLO de los fragmentos que cambiaron
            API->>FS: 7. Actualiza vectores RAG y colección de la web en Firestore
            API->>TG: 8. ✈️ Notifica: "🔄 Fuente actualizada: 2 nuevas entradas publicadas"
        end
    end
```

---

## 3. Arquitectura de Inferencia Dividida y Flujo Agéntico `/plan`

### 3.1 Diagrama 4: Separación Estricta entre Plano de Control (Panel Flutter) y Plano de Datos (Webs Públicas)

```mermaid
flowchart TB
    subgraph Control_Plane["🛠️ PLANO DE CONTROL (Exclusivo Admin desde Flutter — Cuota Privada)"]
        direction TB
        FL["📱 Panel de Control Flutter\n1. Subida de Contexto + Vídeos/Imágenes\n2. Revisión interactiva del /plan\n3. Selector manual de Motores IA y Colecciones BD"]
        Planner["🧭 Agente Planeador (/plan Harness)\nModelos: Gemini Pro / Claude / Codex / OpenRouter / Local\nAnaliza fuentes y propone el SiteBlueprint"]
        Builder["🏗️ Agente Constructor (Builder)\nProvisiona colecciones Firestore, índices RAG y genera Astro/React"]
        FL -->|1. Envía fuentes e idea| Planner
        Planner -->|2. Propone /plan detallado| FL
        FL -->|3. Admin ajusta selectores y aprueba| Builder
    end

    subgraph Data_Plane["🌍 PLANO DE DATOS / RUNTIME (Tráfico Público por cada Web — Cuotas Aisladas + Rate Limit)"]
        direction TB
        AstroWeb["⚡ Web Generada en Astro + React\n(portfolio, repo-github, comparador, noticias)"]

        subgraph Engines["Motores de Ejecución Seleccionables por Componente"]
            E_DB["🗄️ 1. Motor de Base de Datos Directo (0 Tokens)\nConsultas y filtros sobre colecciones Firestore\n(ej. Sección filtrable de Proyectos en tu Portfolio)"]
            E_DEC["🎯 2. Motor de Decisión 'System 1' (Gemini Decisions / Clef / Jev)\ngemini-decision-1 (0 output tokens) / Workers AI (Clef-flash) / Jev API\nEvaluación paralela en ~50-200ms con probabilidades\n(ej. Semáforo 🟢/🟠/🔴 de Portátiles)"]
            E_GEN["✍️ 3. Motor Generativo + RAG 'System 2'\nGemini Flash (AI Studio Free / Vertex) / Ollama / BYOK\nBúsqueda vectorial en Firestore + Síntesis documental\n(ej. Adaptar CV en PDF a una oferta laboral)"]
            E_CRON["⏰ 4. Motor Batch Programado (Cloud Scheduler)\nDetector ETag/SHA-256 + Extracción en background\n(ej. Actualizar Radar de Noticias IA cada 24h)"]
        end

        AstroWeb --> E_DB
        AstroWeb --> E_DEC
        AstroWeb --> E_GEN
        E_CRON --> E_DB
    end

    Builder ==>|Despliega SiteSpec y configura InferenceBindings| Data_Plane
```

### 3.2 Cómo funciona el `/plan` Agéntico en Flutter y la Decisión de Base de Datos vs. Motores IA
Cuando en el **Panel de Control en Flutter** creas un sitio y adjuntas tus fuentes, el botón **"Generar `/plan` de Arquitectura"** invoca al Agente Planeador. Este analiza los datos y te devuelve en pantalla una propuesta interactiva (`SiteBlueprint`) dividida en 3 decisiones que recomienda automáticamente y que **tú puedes modificar con selectores manuales**:

1. **Decisión de Almacenamiento por Sección (`¿Cuándo usar Base de Datos vs. RAG vs. Estático?`)**:
   * **Colección Estructurada en Base de Datos (`Firestore Collection`)**: El planeador la recomienda cuando detecta listas de entidades que el visitante querrá **filtrar, ordenar o paginar** sin gastar tokens de IA (ej. la **sección de `Proyectos` en tu Portfolio** filtrable por lenguaje/tecnología, el catálogo de portátiles ya analizados o el histórico de noticias). Define automáticamente el esquema de la colección (`sites/{site_id}/collections/{name}`).
   * **Índice Vectorial (`Firestore Vector Search`)**: Lo recomienda para bloques de conocimiento denso (tu CV completo, detalles de experiencia, documentación técnica de un repo) que alimentarán consultas semánticas.
   * **Estático + CDN (`Cloud Storage`)**: Para secciones de presentación fija, galerías de imágenes y reproductores de vídeo.

2. **Decisión del Motor de Inferencia por cada Widget Interactivo (Plano de Datos)**:
   Para cada componente interactivo de la web, el `/plan` recomienda el motor óptimo y te muestra un selector en Flutter:

| Motor en el Selector de Flutter | Modelos Soportados | ¿Por qué y cuándo lo recomienda el `/plan`? | Ejemplo Real |
| :--- | :--- | :--- | :--- |
| **`DECISION_MODEL` (System 1: `Gemini Decisions` / `Clef` / `Jev`)** | **Gemini Decisions API (`gemini-decision-1` vía `client.decisions.create` en `google-genai` `v1beta`)**, **Clef / Clef-flash** (Cloudflare Workers AI Free Tier) y **Jev API** (TypeSafe AI) | A diferencia de un LLM generativo que escribe prosa token a token, un **Decision Model** evalúa el estado de entrada (texto o multimodal hasta 262k tokens) contra hasta 1.000 preguntas tipadas (`noul`, `choice`, `score`) en una sola pasada (*prefill*, ~50–200 ms) con **0 tokens de salida facturados** y devuelve **probabilidades calibradas** para cada opción (`strong` / `medium` / `weak`). | **Comparador de Portátiles**: Puntúa cada componente (CPU, RAM, GPU, Batería) en **🟢 Fuerte / 🟠 Medio / 🔴 Flojo** con su % de confianza exacto y latencia mínima. |
| **`GENERATIVE_RAG` (System 2: `Gemini` / `Vertex` / `Local`)** | **Gemini Flash/Pro** (`google-genai`: AI Studio Free Tier o Vertex AI con créditos GCP), **Ollama Local** (Cloudflare Tunnel) y **BYOK** | Cuando el widget necesita recuperar contexto relevante mediante búsqueda vectorial (`find_nearest` en Firestore) y redactar un documento nuevo o respuesta abierta a partir del texto del visitante. | **Adaptador de CV en tu Portfolio**: Cruza la oferta de trabajo pegada por el reclutador con tu RAG y maqueta un CV personalizado en PDF (ES/EN). |
| **`SCHEDULED_EXTRACTOR` (Cron + `SHA-256`)** | **markdown.new** + **Gemini Flash / Local** vía `Cloud Scheduler` | Cuando el contenido depende de URLs externas o repos de GitHub actualizables. Procesa la IA en background solo si el hash `SHA-256` cambió y guarda el resultado en una colección de Firestore. | **Radar de Novedades IA** o sincronización de *releases* en la **Web de un Repo de GitHub**. |
| **`DATABASE_ONLY` (0 Tokens en Runtime)** | Consultas directas a **Firestore** + **Cloudflare CDN** | Cuando la interactividad consiste en filtrar tarjetas, reproducir vídeos o buscar por etiquetas sobre datos ya estructurados durante el build. | **Sección de Proyectos de tu Portfolio** o galería multimedia de un repositorio. |

### 3.3 Diagrama 5: Secuencia Completa (`Fase /plan en Flutter` -> `Build` -> `Ejecución Multipropósito en Runtime`)

```mermaid
sequenceDiagram
    autonumber
    participant Admin as 📱 Admin (Panel Flutter)
    participant API as 🚀 FastAPI (Control Plane)
    participant GCS as 🪣 Cloud Storage
    participant FS as 🔥 Firestore (DB + RAG)
    participant Web as ⚡ Web Pública (Astro + React)
    participant Clef as 🎯 System 1 (gemini-decision-1 / Clef / Jev)
    participant Gem as ✨ Gemini / Vertex / Local

    rect rgb(235, 245, 255)
    Note over Admin,FS: FASE 1: Creación y /plan Agéntico (Plano de Control — Cuota Admin)
    Admin->>GCS: 1. Sube imágenes, vídeos y PDFs mediante Signed URLs
    Admin->>API: 2. Envía fuentes (URLs, GitHub, PDFs) y solicita /plan
    API->>Gem: 3. Agente Planeador analiza fuentes y diseña el SiteBlueprint
    API-->>Admin: 4. Muestra /plan en Flutter (Secciones + Colecciones BD + Motores IA recomendados)
    Admin->>API: 5. Ajusta selectores (ej. confirma BD para 'Proyectos' y gemini-decision-1/Clef/Jev para semáforo) y Aprueba
    API->>FS: 6. Provisiona colecciones BD, indexa vectores RAG y publica SiteSpec
    end

    rect rgb(240, 255, 240)
    Note over FS,Gem: FASE 2: Tráfico de Visitantes Aislado por Motor (Plano de Datos — Cuota Pública)
    Web->>FS: Ruta A (Motor BD): Filtra la colección 'projects' por tecnología (0 tokens IA)
    Web->>API: Ruta B (Motor Decisión System 1): Visitante introduce portátil a evaluar
    API->>Clef: Evalúa especificaciones en paralelo contra rúbrica (gemini-decision-1/Clef/Jev en ~100ms, 0 output tokens)
    Clef-->>Web: Devuelve probabilidades calibradas: RAM=🟢(94%), GPU=🟠(78%), Batería=🔴(89%)
    Web->>API: Ruta C (Motor Generativo RAG System 2): Reclutador pega oferta de empleo
    API->>FS: Vector Search (find_nearest) sobre experiencia y repos del autor
    API->>Gem: Genera CV adaptado a la oferta (ES/EN)
    Gem-->>Web: Devuelve CV personalizado listo para descargar en PDF
    end
```

### 3.4 Diagrama 7: Arquitectura del Servidor MCP (`FastMCP` sobre SSE)
El servidor MCP se monta directamente como sub-aplicación ASGI dentro de FastAPI (`app.mount("/mcp", mcp.sse_app())`), exponiendo la ruta `/mcp/sse` protegida mediante cabecera `Authorization: Bearer <MCP_ADMIN_TOKEN>` y reutilizando los mismos servicios internos del backend:

```mermaid
flowchart LR
    subgraph Clients["🤖 Clientes MCP Externos"]
        Claude["Claude Desktop"]
        Cursor["Cursor IDE"]
        OpenCode["OpenCode / CLI"]
    end

    subgraph Backend["🚀 GCP Cloud Run (Contenedor FastAPI)"]
        FastAPI["FastAPI App (:8080)"]
        subgraph Mount["Ruta /mcp/sse"]
            FastMCP["Servidor FastMCP (Transporte SSE)"]
        end
        Services["Servicios Compartidos:\n• SiteService (Blueprints y Colecciones BD)\n• RAGService (Firestore Vector Search)\n• SyncService (Detección ETag/SHA-256)\n• TelegramNotifier"]
    end

    Clients -->|HTTPS + SSE + Bearer Token| FastMCP
    FastAPI --> Services
    FastMCP --> Services
```

**Herramientas (`@mcp.tool()`) expuestas a agentes externos**:
1. `list_sites_status() -> list[dict]`: Lista los sitios web creados, su subdominio, estado y fecha de última sincronización.
2. `get_site_blueprint(site_id: str) -> dict`: Devuelve el `SiteBlueprint` (secciones, colecciones de BD en Firestore y motores `gemini-decision-1`/`Clef`/`Jev` o `Gemini` asignados).
3. `query_site_rag(site_id: str, query: str, top_k: int = 4) -> list[str]`: Ejecuta búsqueda vectorial (`find_nearest`) en Firestore sobre el contexto del sitio.
4. `trigger_site_sync(site_id: str, force: bool = False) -> dict`: Dispara la comprobación `ETag`/`SHA-256` sobre las fuentes del sitio, actualiza vectores si hubo cambios y envía alerta a **Telegram**.

---

## 4. Defensa de Arquitectura ("Cloud Council"): ¿Por qué cada tecnología y cuándo falla?

Esta tabla responde directamente a las preguntas de tribunal/entrevista: **¿Qué problema empresarial resuelve? ¿Por qué esto y no otras opciones? ¿En qué escenario falla (puntos flojos) y cómo se mitiga?**

| Componente | Elección en el Proyecto | ¿Por qué esto y NO otras alternativas? | ¿En qué escenario falla? (Puntos flojos y mitigación) |
| :--- | :--- | :--- | :--- |
| **Panel de Control Admin** | **Flutter Web** (`/admin_panel`, compilado a Web SPA por ahora) | Separar el **Panel de Control en Flutter Web** de las **Webs Generadas en Astro + React** te da una interfaz rica y reactiva para revisar el `/plan` agéntico, gestionar selectores de IA/BD y subir vídeos pesados en una SPA privada, sin meter el peso del motor Canvas/WASM de Flutter (~2 MB) en las webs públicas que visitan los reclutadores (que se mantienen ultraligeras en Astro). | **Punto flojo**: Mantener sincronizados los esquemas de datos del `/plan` entre Dart y Python. **Mitigación**: Contratos tipados mediante la especificación `OpenAPI 3.1` autogenerada por FastAPI. |
| **Webs Generadas (Output Público)** | **Astro + React + Tailwind (`shadcn/ui`)** con Motor Multisitio + Exportador `.zip` | Carga instantánea (0 JS innecesario salvo en las "islas" interactivas de React), SEO perfecto, soporte de subdominios dinámicos y posibilidad de exportar cualquier web como proyecto estático independiente. | **Punto flojo**: Si la IA genera CSS arbitrario puede romper la coherencia visual o introducir XSS. **Mitigación**: Saneo estricto **HTML5/CSS con `nh3`**, clases `.awb-*` + variables **`--awb-*` (*Design Tokens* con 8 presets e importador `DESIGN.md`)** + *slots* especiales + modo **Sandbox `iframe`** aislado. |
| **Inferencia Runtime: Modelos de Decisión vs. Generativos** | **Dualidad System 1 (`Gemini Decisions` [`gemini-decision-1`] / `Clef` / `Jev`) + System 2 (`Gemini` / `Vertex` / `Local`)** | Usar un LLM generativo estándar para clasificar características (como el semáforo de portátiles) es más lento, caro y puede fallar al formatear el JSON. **`gemini-decision-1` (Gemini Decisions API en `v1beta`), `Clef` (Workers AI) y `Jev`** evalúan todas las preguntas (`noul`, `choice`, `score`) en una sola pasada de *prefill* (~50–200 ms) con **0 tokens de salida** devolviendo probabilidades calibradas. | **Punto flojo**: Los Decision Models evalúan opciones cerradas y no redactan textos largos. **Mitigación**: El `/plan` asigna `gemini-decision-1`/`Clef`/`Jev` a la puntuación/clasificación y `Gemini`/RAG a la redacción de documentos o CVs. |
| **Separación de Inferencia** | **Control Plane Gateway (Admin) separado de Data Plane Gateway (Visitantes)** | Evita que un pico de visitantes públicos en una web generada consuma la cuota de modelos con la que tú administras y construyes sitios desde Flutter. | **Punto flojo**: Requiere gestionar límites y claves por ámbito. **Mitigación**: Objeto `InferenceBinding` por sitio con *Rate Limiting* por IP, caché en Firestore y soporte **BYOK** para visitantes. |
| **Cómputo Serverless** | **GCP Cloud Run** (Contenedor Docker con FastAPI + FastMCP) | **Vs AWS Lambda / Cloud Functions**: Permite empaquetar todo el ecosistema Python + MCP en Docker sin límites rígidos de librerías, soporta alta concurrencia por instancia y escala a **0 instancias ($0/mes en reposo)**. **Vs GKE**: Kubernetes cobra por nodos activos 24/7. | **Punto flojo**: *Cold Start* (~1–2 s tras inactividad). **Mitigación**: Imagen Docker `python:3.12-slim` multi-stage con `uv` y cacheo de las webs y vídeos en **Cloudflare CDN**. |
| **Base de Datos + Vectores (RAG)** | **GCP Firestore** (Colecciones dinámicas NoSQL + Vector Search `find_nearest`) | **Vs Cloud SQL (PostgreSQL)**: En GCP, Cloud SQL **no tiene capa gratuita permanente** (~10–15 $/mes mínimo porque no escala a cero). Firestore ofrece **1 GiB y 50.000 lecturas/día gratis para siempre**, permite crear colecciones al vuelo cuando el `/plan` lo decide (ej. `projects`) y soporta búsqueda vectorial nativa para el RAG sin pagar Pinecone. | **Punto flojo**: No soporta `JOINs` relacionales complejos. **Mitigación**: Cada sitio (`site_id`) es un documento/subcolección autónoma que no necesita `JOINs` entre sitios distintos. |
| **Subida y Entrega Multimedia** | **GCP Cloud Storage (`Signed URLs`) + Cloudflare CDN** | Subir vídeos a través de Cloud Run chocaría con el límite de 32 MB por request y consumiría CPU. Con **Signed URLs**, Flutter sube los vídeos directo al Bucket de GCS y Cloudflare CDN los distribuye sin gastar ancho de banda de salida. | **Punto flojo**: Capa gratuita de GCS limitada a 5 GB (en regiones US). **Mitigación**: Validación de tamaño en Flutter + *Lifecycle Rules* en Terraform para borrar archivos temporales. |
| **Scraping e Ingesta** | **GitHub API + PDF Parser + `markdown.new` / BeautifulSoup** | **Vs Selenium / Playwright en Cloud Run**: Meter un navegador Chrome Headless dentro del contenedor exige >1 GiB de RAM, encarece Cloud Run y LinkedIn bloquea IPs cloud. Usar `markdown.new` + APIs oficiales + subida del PDF de LinkedIn mantiene el contenedor en **256–512 MiB de RAM**. | **Punto flojo**: No scrapea páginas privadas con login complejo en vivo. **Mitigación**: Importación directa del PDF oficial de LinkedIn desde el panel en Flutter Web. |
| **Interoperabilidad con Agentes Externos** | **Servidor MCP (`FastMCP` sobre SSE montado en `/mcp/sse`)** | **Vs API REST aislada**: Exponer el protocolo estándar MCP sobre SSE permite que clientes como `Claude Desktop`, `Cursor` u `OpenCode` consulten tu RAG o sincronicen tus sitios sin programar integraciones a medida, reutilizando los mismos servicios internos de FastAPI. | **Punto flojo**: Si el endpoint SSE quedara abierto, un agente externo no autorizado podría disparar acciones. **Mitigación**: Autenticación obligatoria `Authorization: Bearer <MCP_ADMIN_TOKEN>` almacenado en Secret Manager y auditoría inmediata en Telegram. |

---

## 5. Triángulo Funcionalidad – Seguridad – Usabilidad y Optimización de Costes

### 5.1 Diagrama 6: Relación Triangular Funcionalidad – Seguridad – Usabilidad

```mermaid
flowchart LR
    F["⚙️ Funcionalidad\n• Harness /plan Agéntico en Flutter\n• Motores gemini-decision-1/Clef/Jev + Gemini RAG + BD\n• Soporte Imágenes/Vídeos + Multisitio\n• Servidor FastMCP + Exportación .zip"]
    S["🛡️ Seguridad (DevSecOps)\n• Panel Flutter privado (OAuth JWT)\n• Planos de Inferencia Aislados\n• OIDC sin claves JSON en GitHub\n• Trivy + Bandit + Gitleaks + Pydantic"]
    U["✨ Usabilidad\n• Webs Astro + React ultrarrápidas\n• Selector de estilo en 1 clic\n• Multi-idioma (ES/EN)\n• Alertas claras en Telegram"]

    F <---> S
    S <---> U
    U <---> F
```

### 5.2 ¿Cómo evitamos que el coste se dispare en GCP y en APIs de IA?
1. **Escalado acotado en Terraform (`Cloud Run`)**: `min_instance_count = 0` (coste $0 cuando no hay tráfico), `max_instance_count = 2` y `cpu_throttling = true`.
2. **Enrutamiento Inteligente de Coste $0**:
   * **Tareas de clasificación/evaluación**: Se envían a **`Gemini Decisions API` (`gemini-decision-1` — tier gratuito en AI Studio o $0.10/1M input tokens con $0 por tokens de salida)** o a **`Clef` en Cloudflare Workers AI** (10.000 neuronas/día gratis) / modelo local.
   * **Tareas generativas/RAG**: Prioridad a **IA Local (Ollama por Cloudflare Tunnel)** -> fallback a **Google AI Studio Free Tier** (o **Vertex AI** mientras uses los $300 de crédito inicial con interruptor `USE_VERTEX_AI=true/false`) -> opción **BYOK** si el visitante aporta su clave.
   * **Secciones de datos (ej. Proyectos)**: Se sirven desde colecciones de **Firestore** sin invocar a ningún modelo en tiempo de visita.
3. **Caché por Hash en Firestore + Rate Limiting por IP**: Si dos visitantes evalúan el mismo portátil o piden adaptar el CV a la misma oferta, se devuelve el resultado cacheado en `<50 ms` y `0 tokens`. Límite estricto de peticiones públicas por IP/día (`slowapi`).
4. **Detector `ETag` + `SHA-256` en el RAG**: Evita recalcular embeddings cuando una web externa no ha cambiado su texto real.
5. **Alertas de Presupuesto GCP -> Telegram**: Presupuesto configurado en GCP Billing conectado a Pub/Sub -> Cloud Run -> notificación inmediata a tu **Telegram**.

---

## 6. DevSecOps, Git, CI/CD, Terraform y Chaos Engineering ("Intentar romperlo")

### 6.1 Estrategia de Ramas Git y Calidad de Código
* **Flujo Git**: Ramas `main` (producción), `develop` (integración) y `feature/*` / `fix/*` con *Conventional Commits* (`feat:`, `fix:`, `infra:`, `sec:`).
* **Revisión automatizada**: **CodeRabbit** en Pull Requests + protección de rama `main` exigiendo que pasen todos los escaneos de seguridad.

### 6.2 Pipeline CI/CD en GitHub Actions
1. **Escaneo de Secretos**: `Gitleaks` verifica que no existan credenciales ni tokens en el historial.
2. **SAST y Linting Backend (Python)**: `Ruff` + `Bandit` (análisis estático de vulnerabilidades) + `pip-audit` (CVEs en librerías) + `pytest`.
3. **Calidad Panel Admin (Flutter) & Motor Web (Astro)**: `flutter analyze` + `flutter test` y verificación de build de Astro/React.
4. **Escaneo de Contenedores e Infraestructura como Código**: `Trivy` analiza tanto la imagen `Docker` como los archivos **Terraform (`.tf`)** para impedir configuraciones inseguras en GCP.
5. **Despliegue Continuo sin Claves Estáticas (OIDC)**: GitHub Actions se autentica contra GCP usando **Workload Identity Federation** -> sube la imagen a **Artifact Registry** -> despliega en **Cloud Run** multizona.

### 6.3 Carpeta `/chaos` (Chaos Engineering & Pruebas de Estrés con Locust)
Suite lista para ejecutar y grabar en tus vídeos demostrativos:
* **Experimento 1 (Pico de Tráfico y Aislamiento de Planos)**: `Locust` simula 100 usuarios concurrentes atacando las acciones IA de una web generada -> Se demuestra cómo Cloud Run escala instancias multizona, el *Rate Limiter* corta el abuso con `HTTP 429` en el Plano de Datos, y el **Plano de Control (tu Panel en Flutter)** sigue funcionando con latencia normal.
* **Experimento 2 (Apagón de IA Local / Fallback en Vivo)**: Se corta el túnel de Cloudflare hacia tu Ollama local en mitad de una prueba -> El *Circuit Breaker* conmuta automáticamente a Gemini / Vertex AI sin que ninguna petición falle.
* **Experimento 3 (Fallo Crítico y Alerta Real a Telegram)**: Disparo controlado de error 500 (`/api/v1/admin/chaos/trigger-500`) -> Capturado por **Cloud Logging & Monitoring**, que envía la alerta en tiempo real a tu bot de **Telegram**.

---

## 7. Plan de Ejecución por Fases (De Cero a los 4 Sitios Finales)

### Fase 1: Prototipo en Docker del Backend, Agente `/plan` y Motores de Inferencia (`Gemini Decisions`/`Clef`/`Jev` + `Gemini`/Local)
- [ ] Inicializar el monorepo con licencia `MIT` y estructura limpia:
  * `/backend` (FastAPI + Agente `/plan` & Builder + Gateway de Inferencia Dual + FastMCP + Telegram Notifier)
  * `/admin_panel` (App en Flutter Web — SPA privada — para controlar toda la plataforma)
  * `/web_engine` (Motor Multisitio y Exportador en Astro + React + Tailwind)
  * `/infra` (Módulos Terraform para GCP + Cloudflare Workers AI)
  * `/chaos` (Scripts de pruebas de estrés y caos con Locust)
- [ ] Crear `Dockerfile` multi-stage optimizado y `docker-compose.yml` para desarrollo local.
- [ ] Implementar en `/backend`:
  1. **Gateway de Inferencia Dual (Control Plane vs. Data Plane)**: Conector para **Modelos de Decisión (`Gemini Decisions API` [`gemini-decision-1`] / `Clef` en Cloudflare Workers AI / `Jev` / fallback calibrado)** y conector para **Modelos Generativos + Embeddings (`google-genai` con interruptor AI Studio/Vertex + Ollama Local + BYOK)**.
  2. **Agente Planeador (`/api/v1/admin/sites/plan`) y Constructor (`/build`)**: Analiza las fuentes y devuelve el `SiteBlueprint` recomendando secciones, colecciones de Base de Datos en Firestore y motores de inferencia por widget.
  3. **Gestor de Multimedia (`Signed URLs`)**, notificaciones a **Telegram** y servidor **FastMCP**.

### Fase 2: Ingesta RAG (`ETag`/`SHA-256`), Colecciones Dinámicas en BD y Motor Web (`Astro + React`)
- [ ] Implementar conectores de fuentes en el backend: cliente **GitHub API**, parser **PDF/TXT** y extractor web vía `markdown.new` con detector de cambios (`ETag` + `SHA-256`).
- [ ] Construir `/web_engine` en **Astro + React + Tailwind** capaz de:
  1. Renderizar dinámicamente por subdominio cualquier sitio generado leyendo sus colecciones de Firestore (ej. `projects`, `news`), vídeos/imágenes de Cloud Storage, selector de temas (*Design Tokens* `--awb-*`), bloques HTML/CSS saneados + `special_slot`s, modo **Sandbox `iframe`** y soporte **ES/EN**.
  2. Conectar cada widget interactivo con su motor asignado en el `/plan` (`DATABASE_ONLY`, `DECISION_MODEL` con `gemini-decision-1`/`Clef`/`Jev`, o `GENERATIVE_RAG` con `Gemini`).
  3. Exportar cualquier web generada como paquete `.zip` listo para desplegar.

### Fase 3: Panel de Control Admin en Flutter Web (con Interfaz `/plan`)
- [ ] Construir la aplicación en **Flutter Web** (`/admin_panel`, compilada con `flutter build web` como SPA privada) con autenticación Admin:
  1. **Creador de Proyectos y Subida Multimedia**: Formulario para añadir repos de GitHub, PDFs, URLs externas y subir imágenes/vídeos mediante *Signed URLs*.
  2. **Mesa de Diseño `/plan` Interactiva**: Muestra el plan propuesto por el agente (secciones, colecciones de Base de Datos recomendadas y motores de IA sugeridos) con selectores manuales para cambiar cualquier opción antes de pulsar **"Aprobar Plan y Publicar Web"**.
  3. **Dashboard de Estado, Cuotas y Exportación**: Consumo separado del Plano Admin vs. Plano Visitantes, estado de los proveedores (`gemini-decision-1`/`Clef`/`Jev`, `Gemini`/`Vertex`, `Túnel Local`), test de alertas a Telegram y descarga del `.zip`.

### Fase 4: Terraform, CI/CD DevSecOps, Chaos Testing y Generación de las 4 Webs Reales
- [ ] Escribir los módulos **Terraform** (`/infra`) para GCP (`Cloud Run`, `Firestore`, `Cloud Storage`, `Secret Manager`, `Artifact Registry`, `Cloud Scheduler`, `Monitoring`) y configurar el pipeline **GitHub Actions** (`Gitleaks`, `Bandit`, `pip-audit`, `Trivy`, `pytest`, `flutter test`).
- [ ] Ejecutar las pruebas de **Chaos Engineering** en `/chaos` con `Locust`.
- [ ] **Prueba de Fuego Final (Dogfooding)**: Usar nuestro propio **Panel de Control en Flutter** para planificar (`/plan`) y generar las 4 webs reales:
  1. **Tu Portfolio personal** (con colección de BD para la sección de `Proyectos` + motor `Gemini RAG` para descargar el CV adaptado a ofertas).
  2. **La Landing Page de un Repo de GitHub** (con vídeos e imágenes demostrativas subidas desde Flutter).
  3. **El Comparador de Portátiles** (con el motor de decisión `gemini-decision-1`/`Clef`/`Jev` evaluando componentes en 🟢/🟠/🔴 con probabilidades calibradas).
  4. **El Portal de Novedades IA** (con actualización diaria programada y detección de cambios `SHA-256`).

---

## 8. Evolución Arquitectura v3 (Estudio Unificado en 1 Paso, Harness SSE y Secciones Especiales Repetibles)

La versión v3 consolida el ciclo de vida de creación, diseño, ejecución y mantenimiento en un modelo unificado sin perder las 5 pestañas de `/admin_panel` ni el techo operativo de **$0/mes**:

* **Estudio Unificado en 1 Paso y 4 Bloques (`Crear Proyecto`)**:
  1. **Identidad, Topología e Instrucciones**: `site_id` unificado como subdominio DNS (bloqueado con candado tras primera publicación), topología multi-cloud, título, instrucciones generales y documentos/imágenes de referencia en GCS (`drafts/<blueprint_id>/` con borrado automático a 7 días).
  2. **Sistema de Diseño (`--awb-*`) e Idiomas**: 8 presets curados (`minimal`, `terminal`, `bento`, `brutalist`, `obsidian`, `editorial`, `swiss`, `nordic`) con previsualización interactiva + importador genérico de tokens desde `DESIGN.md`/CSS (`POST /api/v1/admin/design-tokens/parse`, 0 tokens LLM), y selección flexible de idiomas (`ES`, `EN` o `ES+EN`, ocultando el conmutador en webs monolingües).
  3. **Conexiones Nombradas, Seguridad y Presupuestos**: Selectores de conexión (`Creación`, `Webs`, `Decisiones`, `Guardrail`), `visitor_rate_limit_per_min` y `HarnessBudgetLimits`.
  4. **Secciones Especiales Repetibles (`0..N`)**:
     * **`catalog` (`CatalogIsland`)**: Modo `manual` (autoría 1 a 1 de vídeo/imagen + metadatos a 0 tokens LLM) o `ai_auto` (la IA estructura las imágenes/vídeos y docs en colecciones Firestore).
     * **`evaluator` (`SemaphoreEvaluator`)**: Motor de Decisión System 1 con instrucciones/archivos de referencia guardados para inferencia runtime, rúbricas ponderadas `noul`/`choice`/`score` y **Score Global Ponderado** (`global_score`).
     * **`rag` (`RagSynthesisBox`)**: Vectores Firestore estrictamente aislados por `section_id` (`rag_chunks` con índice compuesto `(site_id, section_id, embedding)`), doble bloqueo en prompt (`<allowed_task>`) y clasificador System 1 con política `fail_open`/`fail_closed`.
     * **`sync_sources`**: URLs `markdown.new`/repos GitHub con frecuencia configurable (`manual`/`6h`/`12h`/`24h`/`7d`) y parcheo quirúrgico LLM solo sobre bloques con `source_section_id` vía el dispatcher único horario de Cloud Scheduler (`POST /api/v1/admin/sync/dispatch`).
* **Persistencia Previa de Borradores, Consola SSE con Checkpoints y Rollback de Versiones**:
  * Toda ejecución agéntica autoguarda el borrador (`POST /api/v1/admin/projects/draft`) antes de llamar a ningún LLM, corre con límite acotado de 7 pasos en Cloud Run (`timeout = 900s`), emite *heartbeats* SSE cada 15 s (`POST /api/v1/admin/projects/run`), permite **Cancelar** (`/runs/{run_id}/cancel`) y **Reanudar desde el paso $N$**, envía alerta a **Telegram** si falla y deja intacto cualquier `SiteSpec` previamente publicado.
  * Los cambios que no requieren IA generativa (`color`, `DESIGN.md`, conexiones, `rate-limit`, textos `catalog manual`, `custom_domain`) se aplican al instante a **0 tokens** (`POST /api/v1/admin/projects/apply-config`), y `Mis Sitios Web` conserva hasta **10 versiones históricas** (`GET .../versions`, `POST .../versions/{v}/restore`) para revertir en 1 clic sin coste LLM.
