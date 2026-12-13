import { useEffect, useState } from "react";
import type { LocaleCode } from "../../types/openapi.ts";

export interface MaintenanceScreenProps {
  reason: string;
  initialLocale: LocaleCode;
  hostLabel: string;
  siteTitle?: string | null;
}

interface ReasonCopy {
  badge: string;
  title: string;
  detail: string;
}

interface CopyBundle {
  localeLabel: string;
  retryLabel: string;
  reasons: Record<string, ReasonCopy>;
}

const COPY: Record<LocaleCode, CopyBundle> = {
  es: {
    localeLabel: "Idioma",
    retryLabel: "Volver a intentar",
    reasons: {
      maintenance: {
        badge: "En mantenimiento",
        title: "Estamos realizando mejoras",
        detail:
          "Este sitio se encuentra en mantenimiento temporal. Volveremos a estar disponibles muy pronto.",
      },
      root_unassigned: {
        badge: "Próximamente",
        title: "Este espacio se está preparando",
        detail:
          "Todavía no hay contenido publicado en esta dirección. Vuelve a visitarnos pronto.",
      },
      not_found: {
        badge: "No disponible",
        title: "Sitio no encontrado",
        detail:
          "No hemos encontrado ninguna página publicada en esta dirección. Comprueba el enlace o inténtalo más tarde.",
      },
      backend_unreachable: {
        badge: "Pausa breve",
        title: "Volvemos en unos instantes",
        detail:
          "El sitio está tardando un poco más de lo habitual en responder. Inténtalo de nuevo en unos segundos.",
      },
    },
  },
  en: {
    localeLabel: "Language",
    retryLabel: "Try again",
    reasons: {
      maintenance: {
        badge: "Under maintenance",
        title: "We're making improvements",
        detail:
          "This site is temporarily undergoing maintenance. We'll be back online shortly.",
      },
      root_unassigned: {
        badge: "Coming soon",
        title: "This space is getting ready",
        detail:
          "There's no published content at this address yet. Please check back soon.",
      },
      not_found: {
        badge: "Unavailable",
        title: "Site not found",
        detail:
          "We couldn't find a published page at this address. Please check the link or try again later.",
      },
      backend_unreachable: {
        badge: "Brief pause",
        title: "Back in a moment",
        detail:
          "This site is taking a little longer than usual to respond. Please try again in a few seconds.",
      },
    },
  },
};

export function MaintenanceScreen({
  reason,
  initialLocale,
  hostLabel,
  siteTitle,
}: MaintenanceScreenProps) {
  const [locale, setLocale] = useState<LocaleCode>(initialLocale);

  useEffect(() => {
    if (typeof document !== "undefined") {
      document.documentElement.lang = locale;
    }
  }, [locale]);

  const copy = COPY[locale];
  const reasonInfo = copy.reasons[reason] ?? copy.reasons.maintenance;
  const trimmedTitle = siteTitle?.trim();
  const displayName = trimmedTitle || hostLabel;
  const showHostSublabel = Boolean(trimmedTitle && trimmedTitle !== hostLabel);

  const handleReload = () => {
    if (typeof window !== "undefined") {
      window.location.reload();
    }
  };

  return (
    <div className="awb-maintenance-shell flex min-h-screen flex-col transition-colors duration-200">
      <header className="mx-auto flex w-full max-w-2xl items-center justify-between gap-4 px-6 pt-8">
        <div className="min-w-0">
          <p className="truncate text-sm font-medium tracking-tight text-[var(--awb-m-text)]">
            {displayName}
          </p>
          {showHostSublabel && (
            <p className="truncate text-xs text-[var(--awb-m-muted)]">
              {hostLabel}
            </p>
          )}
        </div>

        <div
          className="inline-flex shrink-0 items-center gap-0.5 rounded-full border border-[var(--awb-m-border)] bg-[var(--awb-m-surface)] p-0.5"
          role="group"
          aria-label={copy.localeLabel}
        >
          {(["es", "en"] as LocaleCode[]).map((loc) => {
            const active = locale === loc;
            return (
              <button
                key={loc}
                type="button"
                aria-pressed={active}
                onClick={() => setLocale(loc)}
                className={`rounded-full px-2.5 py-1 text-xs font-semibold uppercase tracking-wide transition ${
                  active
                    ? "bg-[var(--awb-m-btn-bg)] text-[var(--awb-m-btn-text)]"
                    : "text-[var(--awb-m-muted)] hover:text-[var(--awb-m-text)]"
                }`}
              >
                {loc}
              </button>
            );
          })}
        </div>
      </header>

      <main className="mx-auto flex w-full max-w-2xl flex-1 items-center px-6 py-16">
        <section className="w-full max-w-lg space-y-6">
          <div className="inline-flex items-center gap-2 rounded-full border border-[var(--awb-m-border)] bg-[var(--awb-m-surface)] px-3 py-1 text-xs font-medium text-[var(--awb-m-muted)]">
            <span
              className="inline-block h-1.5 w-1.5 rounded-full bg-[var(--awb-m-dot)]"
              aria-hidden="true"
            />
            <span>{reasonInfo.badge}</span>
          </div>

          <div className="space-y-4">
            <h1 className="awb-maintenance-heading text-3xl font-semibold leading-tight tracking-tight text-[var(--awb-m-text)] sm:text-4xl">
              {reasonInfo.title}
            </h1>
            <p className="text-base leading-relaxed text-[var(--awb-m-muted)]">
              {reasonInfo.detail}
            </p>
          </div>

          <div className="pt-2">
            <button
              type="button"
              onClick={handleReload}
              className="inline-flex items-center gap-2 rounded-full bg-[var(--awb-m-btn-bg)] px-5 py-2.5 text-sm font-medium text-[var(--awb-m-btn-text)] transition hover:opacity-85 focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--awb-m-accent)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--awb-m-bg)]"
            >
              <svg
                viewBox="0 0 16 16"
                fill="none"
                stroke="currentColor"
                strokeWidth="1.6"
                strokeLinecap="round"
                strokeLinejoin="round"
                className="h-4 w-4"
                aria-hidden="true"
              >
                <path d="M13.5 8a5.5 5.5 0 1 1-1.35-3.61" />
                <path d="M13.5 2.75v2.75h-2.75" />
              </svg>
              <span>{copy.retryLabel}</span>
            </button>
          </div>
        </section>
      </main>
    </div>
  );
}
