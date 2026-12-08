import type { LocaleCode, RetrievedWebSource, SiteSpec } from "../../types/openapi.ts";
import { t } from "../../lib/i18n.ts";

export function SpinnerIcon({ className = "h-4 w-4" }: { className?: string }) {
  return (
    <svg
      className={`animate-spin ${className}`}
      viewBox="0 0 24 24"
      fill="none"
      aria-hidden="true"
    >
      <circle
        cx="12"
        cy="12"
        r="10"
        stroke="currentColor"
        strokeWidth="3"
        className="opacity-25"
      />
      <path
        fill="currentColor"
        d="M4 12a8 8 0 018-8v3a5 5 0 00-5 5H4z"
        className="opacity-90"
      />
    </svg>
  );
}

export function EuAiActNotice({
  spec,
  locale,
  onOpenLegal,
}: {
  spec: SiteSpec;
  locale: LocaleCode;
  onOpenLegal?: () => void;
}) {
  return (
    <p className="text-[11px] leading-relaxed text-awb-muted">
      {t(spec, locale, "ai_inline_notice")}{" "}
      {onOpenLegal && (
        <button
          type="button"
          onClick={onOpenLegal}
          className="text-awb-accent underline underline-offset-4 hover:opacity-80"
        >
          {t(spec, locale, "footer_legal_link")}
        </button>
      )}
    </p>
  );
}

export function RetrievedWebSourcesList({
  sources,
  className = "space-y-1.5 text-xs",
}: {
  sources: RetrievedWebSource[];
  className?: string;
}) {
  const safeSources = sources.filter((src) => src.url.startsWith("https://"));
  if (safeSources.length === 0) return null;

  return (
    <ul className={className}>
      {safeSources.map((src) => (
        <li
          key={`${src.mode}-${src.url}`}
          className="flex items-center justify-between gap-2"
        >
          <a
            href={src.url}
            target="_blank"
            rel="noopener noreferrer"
            className="truncate font-medium text-awb-accent underline underline-offset-4"
          >
            {src.title || src.url}
          </a>
          <span className="shrink-0 rounded-full border border-awb-border px-2 py-0.5 text-[10px] uppercase text-awb-muted">
            {src.mode === "url_fetch" ? "URL" : "Search"}
          </span>
        </li>
      ))}
    </ul>
  );
}
