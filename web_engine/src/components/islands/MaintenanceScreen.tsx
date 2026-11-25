import { useCallback, useEffect, useId, useState } from "react";
import type { CSSProperties, PointerEvent } from "react";
import type { LocaleCode, ResolveSiteResponse } from "../../types/openapi.ts";

export interface MaintenanceScreenProps {
  reason: string;
  initialLocale: LocaleCode;
  hostLabel: string;
  siteTitle?: string | null;
  queryKind: "root" | "subdomain" | "site_id";
  queryValue?: string | null;
  apiBaseUrl: string;
}

type MaintenanceAtmosphere = "orbital" | "terminal" | "minimal";
type ProbeState = "idle" | "checking" | "paused" | "online" | "unreachable";

interface CopyBundle {
  statusBadge: string;
  eyebrow: string;
  title: string;
  subtitle: string;
  checkNow: string;
  checkingNow: string;
  autoRetryLabel: string;
  autoRetryOn: string;
  atmosphereLabel: string;
  diagnosticsTitle: string;
  reasonLabels: Record<string, { title: string; detail: string }>;
  probeMessages: {
    idle: string;
    checking: string;
    paused: string;
    online: string;
    unreachable: string;
  };
  labels: {
    httpCode: string;
    host: string;
    reasonCode: string;
    routeMode: string;
    architecture: string;
    checkedAt: string;
  };
}

const COPY: Record<LocaleCode, CopyBundle> = {
  es: {
    statusBadge: "HTTP 503 · Servicio en espera",
    eyebrow: "Edge Serverless · $0/mes",
    title: "Este espacio web está en mantenimiento",
    subtitle:
      "La infraestructura edge está activa, pero este nodo se encuentra pausado o a la espera de publicación desde Studio.",
    checkNow: "Comprobar disponibilidad ahora",
    checkingNow: "Consultando Data Plane...",
    autoRetryLabel: "Auto-reintento (30s)",
    autoRetryOn: "Próxima comprobación en",
    atmosphereLabel: "Ambiente",
    diagnosticsTitle: "Detalles técnicos Edge / Cloud Run",
    reasonLabels: {
      maintenance: {
        title: "Modo mantenimiento activado",
        detail:
          "El administrador ha puesto este sitio en pausa temporal para revisar contenidos o configuración. Volverá en cuanto se reactive desde Mis Sitios Web.",
      },
      root_unassigned: {
        title: "Dominio raíz sin sitio asignado",
        detail:
          "El dominio principal ya responde en el borde de Cloudflare y Cloud Run, a la espera de asignar un sitio con el tick ⭐ Portfolio raíz en Studio.",
      },
      not_found: {
        title: "Subdominio libre o pendiente de publicación",
        detail:
          "Todavía no hay ningún sitio publicado enlazado a esta dirección. Si acabas de crearlo, publícalo desde Revisar Planes.",
      },
      backend_unreachable: {
        title: "Sincronizando plano de datos serverless",
        detail:
          "El servicio backend está completando un arranque en frío o sincronizando metadatos desde Firestore.",
      },
    },
    probeMessages: {
      idle: "Puedes verificar en tiempo real si el sitio ya está publicado sin recargar toda la página.",
      checking: "Sondeando /api/v1/sites/resolve...",
      paused: "Sigue en mantenimiento o sin asignación pública activa.",
      online: "¡Sitio disponible! Recargando experiencia...",
      unreachable: "No se pudo contactar con el plano de datos todavía. Inténtalo en unos segundos.",
    },
    labels: {
      httpCode: "Estado HTTP",
      host: "Host solicitado",
      reasonCode: "Motivo edge",
      routeMode: "Resolución",
      architecture: "Arquitectura",
      checkedAt: "Último sondeo",
    },
  },
  en: {
    statusBadge: "HTTP 503 · Service Standby",
    eyebrow: "Serverless Edge · $0/mo",
    title: "This web space is in maintenance",
    subtitle:
      "The edge layer is online, while this site is paused or awaiting publication from Studio.",
    checkNow: "Check availability now",
    checkingNow: "Querying Data Plane...",
    autoRetryLabel: "Auto-retry (30s)",
    autoRetryOn: "Next check in",
    atmosphereLabel: "Mood",
    diagnosticsTitle: "Edge / Cloud Run diagnostics",
    reasonLabels: {
      maintenance: {
        title: "Maintenance mode enabled",
        detail:
          "The administrator temporarily paused this site while updating content or configuration. Service resumes immediately once re-enabled.",
      },
      root_unassigned: {
        title: "Root domain awaiting site assignment",
        detail:
          "The apex domain is active across Cloudflare Edge and Cloud Run, waiting for a published site marked with the ⭐ Root Portfolio tick in Studio.",
      },
      not_found: {
        title: "Subdomain unassigned or unpublished",
        detail:
          "No published site currently matches this address. Publish a site with this subdomain from Studio to bring it live.",
      },
      backend_unreachable: {
        title: "Warming up serverless data plane",
        detail:
          "The backend node is completing a cold start or syncing metadata from Firestore.",
      },
    },
    probeMessages: {
      idle: "Verify live availability against the Data Plane without losing your place.",
      checking: "Probing /api/v1/sites/resolve...",
      paused: "Still paused in maintenance or awaiting publication.",
      online: "Site is now live! Reloading...",
      unreachable: "Data plane did not respond yet. Please try again in a few seconds.",
    },
    labels: {
      httpCode: "HTTP status",
      host: "Requested host",
      reasonCode: "Edge reason",
      routeMode: "Resolution",
      architecture: "Architecture",
      checkedAt: "Last check",
    },
  },
};

const ATMOSPHERE_THEMES: Record<
  MaintenanceAtmosphere,
  { labelEs: string; labelEn: string; vars: CSSProperties; scheme: "dark" | "light" }
> = {
  orbital: {
    labelEs: "Orbital",
    labelEn: "Orbital",
    scheme: "dark",
    vars: {
      "--refero-bg": "#060913",
      "--refero-surface": "#0f172a",
      "--refero-text": "#f8fafc",
      "--refero-muted": "#94a3b8",
      "--refero-primary": "#38bdf8",
      "--refero-accent": "#10b981",
      "--refero-border": "rgba(148, 163, 184, 0.24)",
      "--refero-radius": "18px",
      colorScheme: "dark",
    } as CSSProperties,
  },
  terminal: {
    labelEs: "Terminal",
    labelEn: "Terminal",
    scheme: "dark",
    vars: {
      "--refero-bg": "#070b08",
      "--refero-surface": "#0f1812",
      "--refero-text": "#e4f5ea",
      "--refero-muted": "#86efac",
      "--refero-primary": "#22c55e",
      "--refero-accent": "#34d399",
      "--refero-border": "rgba(34, 197, 94, 0.34)",
      "--refero-radius": "6px",
      colorScheme: "dark",
    } as CSSProperties,
  },
  minimal: {
    labelEs: "Minimal",
    labelEn: "Minimal",
    scheme: "light",
    vars: {
      "--refero-bg": "#f8fafc",
      "--refero-surface": "#ffffff",
      "--refero-text": "#0f172a",
      "--refero-muted": "#475569",
      "--refero-primary": "#0f172a",
      "--refero-accent": "#0284c7",
      "--refero-border": "rgba(15, 23, 42, 0.14)",
      "--refero-radius": "12px",
      colorScheme: "light",
    } as CSSProperties,
  },
};

export function MaintenanceScreen({
  reason,
  initialLocale,
  hostLabel,
  siteTitle,
  queryKind,
  queryValue,
  apiBaseUrl,
}: MaintenanceScreenProps) {
  const [locale, setLocale] = useState<LocaleCode>(initialLocale);
  const [atmosphere, setAtmosphere] = useState<MaintenanceAtmosphere>("orbital");
  const [probeState, setProbeState] = useState<ProbeState>("idle");
  const [latencyMs, setLatencyMs] = useState<number | null>(null);
  const [checkedAtIso, setCheckedAtIso] = useState<string | null>(null);
  const [autoRetry, setAutoRetry] = useState<boolean>(false);
  const [countdown, setCountdown] = useState<number>(30);
  const [tilt, setTilt] = useState<{ x: number; y: number }>({ x: 0, y: 0 });
  const [pulseCount, setPulseCount] = useState<number>(0);

  const glowGradientId = useId();
  const copy = COPY[locale];
  const reasonInfo = copy.reasonLabels[reason] ?? copy.reasonLabels.maintenance;
  const activeAtmosphere = ATMOSPHERE_THEMES[atmosphere];

  const checkAvailability = useCallback(async () => {
    setProbeState("checking");
    const started = performance.now();
    const params = new URLSearchParams();
    if (queryKind === "subdomain" && queryValue) {
      params.set("subdomain", queryValue);
    } else if (queryKind === "site_id" && queryValue) {
      params.set("site_id", queryValue);
    } else {
      params.set("root", "true");
    }

    const base = apiBaseUrl.trim().replace(/\/+$/, "");
    const resolveUrl = base
      ? `${base}/api/v1/sites/resolve?${params.toString()}`
      : `/api/sites/resolve?${params.toString()}`;
    try {
      const resp = await fetch(resolveUrl, {
        headers: { Accept: "application/json" },
        cache: "no-store",
      });
      setLatencyMs(Math.round(performance.now() - started));
      setCheckedAtIso(new Date().toISOString());

      if (!resp.ok) {
        setProbeState("paused");
        return;
      }

      const data = (await resp.json()) as ResolveSiteResponse;
      if (data.found && !data.maintenance_mode && data.site_spec) {
        setProbeState("online");
        if (typeof window !== "undefined") {
          window.setTimeout(() => window.location.reload(), 450);
        }
        return;
      }
      setProbeState("paused");
    } catch {
      setLatencyMs(Math.round(performance.now() - started));
      setCheckedAtIso(new Date().toISOString());
      setProbeState("unreachable");
    }
  }, [apiBaseUrl, queryKind, queryValue]);

  useEffect(() => {
    if (!autoRetry) {
      setCountdown(30);
      return;
    }

    const timer = window.setInterval(() => {
      setCountdown((prev) => {
        if (prev <= 1) {
          void checkAvailability();
          return 30;
        }
        return prev - 1;
      });
    }, 1000);

    return () => window.clearInterval(timer);
  }, [autoRetry, checkAvailability]);

  const handlePointerMove = (e: PointerEvent<HTMLDivElement>) => {
    const rect = e.currentTarget.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return;
    const normX = ((e.clientX - rect.left) / rect.width - 0.5) * 18;
    const normY = ((e.clientY - rect.top) / rect.height - 0.5) * 18;
    setTilt({ x: normX, y: normY });
  };

  const statusTone =
    probeState === "online"
      ? "#10b981"
      : probeState === "unreachable"
        ? "#f59e0b"
        : "var(--refero-primary)";

  const headline = siteTitle
    ? `${siteTitle} · ${reasonInfo.title}`
    : reasonInfo.title;

  return (
    <div
      data-maintenance-mood={atmosphere}
      style={activeAtmosphere.vars}
      className="awb-grid-backdrop relative min-h-screen overflow-hidden bg-refero-bg text-refero-text transition-colors duration-200"
    >
      <main className="mx-auto flex min-h-screen max-w-5xl flex-col justify-between px-4 py-8 sm:px-6 lg:px-8">
        <header className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex flex-wrap items-center gap-2">
            <span className="refero-badge-accent inline-flex items-center gap-2 px-3 py-1 text-xs font-semibold">
              <span
                className="inline-block h-2 w-2 rounded-full"
                style={{ backgroundColor: statusTone }}
                aria-hidden="true"
              />
              {copy.statusBadge}
            </span>
            <span className="text-xs font-mono text-refero-muted">
              {hostLabel}
            </span>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <div
              className="flex items-center gap-1 rounded-lg border border-refero-border bg-refero-surface p-1"
              role="group"
              aria-label={copy.atmosphereLabel}
            >
              {(Object.keys(ATMOSPHERE_THEMES) as MaintenanceAtmosphere[]).map(
                (key) => {
                  const item = ATMOSPHERE_THEMES[key];
                  const active = atmosphere === key;
                  return (
                    <button
                      key={key}
                      type="button"
                      aria-pressed={active}
                      onClick={() => setAtmosphere(key)}
                      className={`px-2.5 py-1 text-xs font-medium transition ${
                        active
                          ? "bg-refero-primary text-white"
                          : "text-refero-muted hover:text-refero-text"
                      }`}
                      style={{ borderRadius: "var(--refero-radius)" }}
                    >
                      {locale === "es" ? item.labelEs : item.labelEn}
                    </button>
                  );
                },
              )}
            </div>

            <div
              className="flex items-center gap-1 rounded-lg border border-refero-border bg-refero-surface p-1"
              role="group"
              aria-label="Locale"
            >
              {(["es", "en"] as LocaleCode[]).map((loc) => (
                <button
                  key={loc}
                  type="button"
                  aria-pressed={locale === loc}
                  onClick={() => setLocale(loc)}
                  className={`px-2.5 py-1 text-xs font-bold uppercase ${
                    locale === loc
                      ? "bg-refero-accent text-slate-950"
                      : "text-refero-muted hover:text-refero-text"
                  }`}
                  style={{ borderRadius: "var(--refero-radius)" }}
                >
                  {loc}
                </button>
              ))}
            </div>
          </div>
        </header>

        <section
          onPointerMove={handlePointerMove}
          onPointerLeave={() => setTilt({ x: 0, y: 0 })}
          className="refero-surface-card my-8 grid items-center gap-8 p-6 shadow-2xl sm:p-10 lg:grid-cols-[1.25fr_0.95fr]"
        >
          <div className="space-y-5">
            <p className="text-xs font-mono uppercase tracking-widest text-refero-accent">
              {copy.eyebrow}
            </p>
            <h1 className="text-3xl font-bold tracking-tight sm:text-4xl">
              {headline}
            </h1>
            <p className="text-sm leading-relaxed text-refero-muted sm:text-base">
              {reasonInfo.detail}
            </p>
            <p className="text-xs text-refero-muted">{copy.subtitle}</p>

            <div className="flex flex-wrap items-center gap-3 pt-2">
              <button
                type="button"
                disabled={probeState === "checking"}
                onClick={() => {
                  setPulseCount((c) => c + 1);
                  void checkAvailability();
                }}
                className="refero-btn-primary px-4 py-2.5 text-sm font-semibold shadow-sm transition hover:opacity-90 disabled:opacity-60"
              >
                {probeState === "checking" ? copy.checkingNow : copy.checkNow}
              </button>

              <button
                type="button"
                aria-pressed={autoRetry}
                onClick={() => setAutoRetry((prev) => !prev)}
                className={`border px-3.5 py-2.5 text-xs font-semibold transition ${
                  autoRetry
                    ? "border-refero-accent bg-refero-accent/15 text-refero-accent"
                    : "border-refero-border text-refero-muted hover:text-refero-text"
                }`}
                style={{ borderRadius: "var(--refero-radius)" }}
              >
                {autoRetry
                  ? `${copy.autoRetryOn} ${countdown}s`
                  : copy.autoRetryLabel}
              </button>
            </div>

            <div
              role="status"
              aria-live="polite"
              className="border border-refero-border bg-refero-bg/60 p-3.5 text-xs text-refero-muted"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <span className="font-medium text-refero-text">
                  {copy.probeMessages[probeState]}
                </span>
                {latencyMs !== null && (
                  <span className="font-mono text-refero-accent">
                    {latencyMs} ms
                  </span>
                )}
              </div>
            </div>

            <details
              className="border border-refero-border bg-refero-bg/40 p-3 text-xs"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              <summary className="cursor-pointer font-semibold text-refero-text">
                {copy.diagnosticsTitle}
              </summary>
              <dl className="mt-3 grid gap-2 sm:grid-cols-2">
                <div>
                  <dt className="text-refero-muted">{copy.labels.httpCode}</dt>
                  <dd className="font-mono font-semibold">503 Service Unavailable</dd>
                </div>
                <div>
                  <dt className="text-refero-muted">{copy.labels.host}</dt>
                  <dd className="font-mono">{hostLabel}</dd>
                </div>
                <div>
                  <dt className="text-refero-muted">{copy.labels.reasonCode}</dt>
                  <dd className="font-mono">{reason}</dd>
                </div>
                <div>
                  <dt className="text-refero-muted">{copy.labels.routeMode}</dt>
                  <dd className="font-mono">
                    {queryKind}
                    {queryValue ? `=${queryValue}` : ""}
                  </dd>
                </div>
                <div>
                  <dt className="text-refero-muted">{copy.labels.architecture}</dt>
                  <dd className="font-mono">Cloud Run min=0 · CF Edge</dd>
                </div>
                <div>
                  <dt className="text-refero-muted">{copy.labels.checkedAt}</dt>
                  <dd className="font-mono">{checkedAtIso ?? "SSR initial"}</dd>
                </div>
              </dl>
            </details>
          </div>

          <div className="flex flex-col items-center justify-center">
            <button
              type="button"
              aria-label="Edge telemetry radar"
              onClick={() => setPulseCount((c) => c + 1)}
              className="group relative flex w-full max-w-[320px] items-center justify-center border border-refero-border bg-refero-bg/60 p-4 transition hover:border-refero-primary focus:outline-none focus:ring-2 focus:ring-refero-primary"
              style={{ borderRadius: "var(--refero-radius)" }}
            >
              <svg
                viewBox="0 0 320 320"
                className="h-64 w-64 select-none"
                role="img"
                aria-hidden="true"
              >
                <defs>
                  <radialGradient id={glowGradientId} cx="50%" cy="50%" r="50%">
                    <stop offset="0%" stopColor={statusTone} stopOpacity="0.34" />
                    <stop offset="100%" stopColor={statusTone} stopOpacity="0" />
                  </radialGradient>
                </defs>

                <circle cx="160" cy="160" r="130" fill={`url(#${glowGradientId})`} />

                <g
                  stroke="currentColor"
                  strokeOpacity="0.22"
                  fill="none"
                  strokeWidth="1.25"
                >
                  <circle cx="160" cy="160" r="122" strokeDasharray="6 6" />
                  <circle cx="160" cy="160" r="88" />
                  <circle cx="160" cy="160" r="54" strokeDasharray="3 5" />
                  <line x1="28" y1="160" x2="292" y2="160" />
                  <line x1="160" y1="28" x2="160" y2="292" />
                </g>

                <g className="awb-orbit-slow">
                  <circle
                    cx="160"
                    cy="38"
                    r="7"
                    fill="var(--refero-primary)"
                  />
                  <circle
                    cx="266"
                    cy="221"
                    r="5"
                    fill="var(--refero-accent)"
                  />
                </g>

                <g className="awb-orbit-reverse">
                  <circle
                    cx="160"
                    cy="248"
                    r="6"
                    fill="var(--refero-accent)"
                  />
                  <circle
                    cx="72"
                    cy="160"
                    r="4.5"
                    fill="var(--refero-primary)"
                  />
                </g>

                <g
                  transform={`translate(${tilt.x.toFixed(1)} ${tilt.y.toFixed(1)})`}
                >
                  <circle
                    cx="160"
                    cy="160"
                    r={28 + (pulseCount % 3) * 2}
                    fill="none"
                    stroke={statusTone}
                    strokeWidth="2"
                    className="awb-beacon-pulse"
                  />
                  <circle
                    cx="160"
                    cy="160"
                    r="16"
                    fill={statusTone}
                    fillOpacity="0.92"
                  />
                  <text
                    x="160"
                    y="164"
                    textAnchor="middle"
                    fill="#090d16"
                    fontSize="11"
                    fontWeight="700"
                    fontFamily="monospace"
                  >
                    503
                  </text>
                </g>
              </svg>
            </button>
          </div>
        </section>

        <footer className="flex flex-wrap items-center justify-between gap-2 text-xs text-refero-muted">
          <span>{copy.title}</span>
          <span className="font-mono">
            AI Web &amp; Portfolio Engine · Data Plane Standby
          </span>
        </footer>
      </main>
    </div>
  );
}
