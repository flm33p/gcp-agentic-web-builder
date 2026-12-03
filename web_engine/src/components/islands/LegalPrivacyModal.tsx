import { useEffect } from "react";
import type { LocaleCode, PublicLegalConfig, SiteSpec } from "../../types/openapi.ts";
import { t } from "../../lib/i18n.ts";

export interface LegalPrivacyModalProps {
  open: boolean;
  onClose: () => void;
  spec: SiteSpec;
  locale: LocaleCode;
  legal?: PublicLegalConfig | null;
}

export function LegalPrivacyModal({
  open,
  onClose,
  spec,
  locale,
  legal,
}: LegalPrivacyModalProps) {
  useEffect(() => {
    if (!open || typeof document === "undefined") return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        onClose();
      }
    };
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  if (!open) return null;

  const ownerName = legal?.owner_name?.trim() || "";
  const contactEmail = legal?.contact_email?.trim() || "";
  const retentionDays = legal?.retention_days ?? 30;

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="awb-legal-modal-title"
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        className="max-h-[85vh] w-full max-w-2xl overflow-y-auto border border-awb-border bg-awb-surface p-6 text-awb-text shadow-2xl"
        style={{ borderRadius: "var(--awb-radius)" }}
      >
        <div className="mb-4 flex items-start justify-between gap-4 border-b border-awb-border pb-3">
          <div>
            <h2
              id="awb-legal-modal-title"
              className="font-heading text-lg font-bold text-awb-text"
            >
              {t(spec, locale, "legal_modal_title")}
            </h2>
            <p className="mt-0.5 text-xs text-awb-muted">
              {t(spec, locale, "legal_modal_subtitle")}
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="border border-awb-border px-3 py-1 text-xs font-semibold text-awb-text hover:opacity-80"
            style={{ borderRadius: "var(--awb-radius)" }}
          >
            {t(spec, locale, "close_label")}
          </button>
        </div>

        <div className="space-y-4 text-xs leading-relaxed text-awb-muted">
          {(ownerName || contactEmail) && (
            <section className="space-y-1 border border-awb-border bg-awb-bg/60 p-3.5" style={{ borderRadius: "var(--awb-radius)" }}>
              <h3 className="font-semibold text-awb-text">
                {t(spec, locale, "legal_owner_heading")}
              </h3>
              {ownerName && (
                <p>
                  <span className="font-medium text-awb-text">
                    {t(spec, locale, "legal_owner_label")}:
                  </span>{" "}
                  {ownerName}
                </p>
              )}
              {contactEmail && (
                <p>
                  <span className="font-medium text-awb-text">
                    {t(spec, locale, "legal_contact_label")}:
                  </span>{" "}
                  <a
                    href={`mailto:${contactEmail}`}
                    className="text-awb-accent underline underline-offset-4"
                  >
                    {contactEmail}
                  </a>
                </p>
              )}
            </section>
          )}

          <section className="space-y-1">
            <h3 className="font-semibold text-awb-text">
              {t(spec, locale, "legal_cookies_heading")}
            </h3>
            <p>{t(spec, locale, "legal_cookies_body")}</p>
          </section>

          <section className="space-y-1">
            <h3 className="font-semibold text-awb-text">
              {t(spec, locale, "legal_telemetry_heading")}
            </h3>
            <p>
              {t(spec, locale, "legal_telemetry_body").replace(
                "{days}",
                String(retentionDays),
              )}
            </p>
          </section>

          <section className="space-y-1">
            <h3 className="font-semibold text-awb-text">
              {t(spec, locale, "legal_ai_heading")}
            </h3>
            <p>{t(spec, locale, "legal_ai_body")}</p>
          </section>

          <section className="space-y-1">
            <h3 className="font-semibold text-awb-text">
              {t(spec, locale, "legal_rights_heading")}
            </h3>
            <p>
              {t(spec, locale, "legal_rights_body")}
              {contactEmail ? ` (${contactEmail})` : "."}
            </p>
          </section>
        </div>
      </div>
    </div>
  );
}
