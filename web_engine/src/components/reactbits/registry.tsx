import type { ReactNode } from "react";
import { useEffect, useMemo, useRef, useState } from "react";

export type ReactBitCategory = "text" | "card" | "background";
export type ReactBitEffectId =
  | "blur-text"
  | "split-text"
  | "shiny-text"
  | "gradient-text"
  | "count-up"
  | "spotlight-card"
  | "tilted-card"
  | "animated-content"
  | "aurora"
  | "dot-grid";

export interface ReactBitDescriptor {
  id: ReactBitEffectId;
  name: string;
  category: ReactBitCategory;
  attrName: "data-awb-fx" | "data-awb-bg";
  replayable: boolean;
  hintEs: string;
  hintEn: string;
}

export const REACTBITS_CATALOG: readonly ReactBitDescriptor[] = [
  {
    id: "blur-text",
    name: "BlurText",
    category: "text",
    attrName: "data-awb-fx",
    replayable: true,
    hintEs: "Revelado palabra a palabra desde desenfoque",
    hintEn: "Staggered word blur-to-sharp reveal",
  },
  {
    id: "split-text",
    name: "SplitText",
    category: "text",
    attrName: "data-awb-fx",
    replayable: true,
    hintEs: "Entrada escalonada ascendente por palabra",
    hintEn: "Staggered upward word entrance",
  },
  {
    id: "shiny-text",
    name: "ShinyText",
    category: "text",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Destello especular diagonal continuo",
    hintEn: "Continuous diagonal metallic sheen",
  },
  {
    id: "gradient-text",
    name: "GradientText",
    category: "text",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Gradiente fluido con --awb-primary y --awb-accent",
    hintEn: "Animated gradient flow using theme tokens",
  },
  {
    id: "count-up",
    name: "CountUp",
    category: "text",
    attrName: "data-awb-fx",
    replayable: true,
    hintEs: "Contador numérico animado desde 0",
    hintEn: "Smooth animated number counter",
  },
  {
    id: "spotlight-card",
    name: "SpotlightCard",
    category: "card",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Mueve el cursor sobre la tarjeta para ver el halo",
    hintEn: "Move pointer across card to reveal spotlight",
  },
  {
    id: "tilted-card",
    name: "TiltedCard",
    category: "card",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Mueve el cursor para inclinar en perspectiva 3D",
    hintEn: "Hover to tilt card in 3D perspective",
  },
  {
    id: "animated-content",
    name: "AnimatedContent",
    category: "card",
    attrName: "data-awb-fx",
    replayable: true,
    hintEs: "Aparición suave al entrar en el viewport",
    hintEn: "Smooth scroll-triggered reveal",
  },
  {
    id: "aurora",
    name: "Aurora",
    category: "background",
    attrName: "data-awb-bg",
    replayable: false,
    hintEs: "Fondo aurora orgánico adaptado al tema",
    hintEn: "Theme-tinted organic aurora backdrop",
  },
  {
    id: "dot-grid",
    name: "DotGrid",
    category: "background",
    attrName: "data-awb-bg",
    replayable: false,
    hintEs: "Mueve el cursor sobre la malla Canvas 2D",
    hintEn: "Move pointer over interactive 2D dot canvas",
  },
] as const;

export function prefersReducedMotion(): boolean {
  if (typeof window === "undefined" || !window.matchMedia) return false;
  return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

export function BlurText({
  text,
  className = "",
}: {
  text: string;
  className?: string;
}) {
  const words = useMemo(() => text.trim().split(/\s+/).filter(Boolean), [text]);
  return (
    <span className={`awb-fx-blur-text ${className}`}>
      {words.map((w, idx) => (
        <span
          key={`${w}-${idx}`}
          className="awb-fx-word"
          style={{ animationDelay: `${idx * 75}ms` }}
        >
          {w}
          {idx < words.length - 1 ? "\u00A0" : ""}
        </span>
      ))}
    </span>
  );
}

export function SplitText({
  text,
  className = "",
}: {
  text: string;
  className?: string;
}) {
  const words = useMemo(() => text.trim().split(/\s+/).filter(Boolean), [text]);
  return (
    <span className={`awb-fx-split-text ${className}`}>
      {words.map((w, idx) => (
        <span
          key={`${w}-${idx}`}
          className="awb-fx-split-word"
          style={{ animationDelay: `${idx * 65}ms` }}
        >
          {w}
          {idx < words.length - 1 ? "\u00A0" : ""}
        </span>
      ))}
    </span>
  );
}

export function ShinyText({
  text,
  className = "",
}: {
  text: string;
  className?: string;
}) {
  return <span className={`awb-fx-shiny-text ${className}`}>{text}</span>;
}

export function GradientText({
  text,
  className = "",
}: {
  text: string;
  className?: string;
}) {
  return <span className={`awb-fx-gradient-text ${className}`}>{text}</span>;
}

export function CountUp({
  target = 99.8,
  suffix = "%",
  prefix = "",
  decimals = 1,
}: {
  target?: number;
  suffix?: string;
  prefix?: string;
  decimals?: number;
}) {
  const [val, setVal] = useState<number>(prefersReducedMotion() ? target : 0);

  useEffect(() => {
    if (prefersReducedMotion()) {
      setVal(target);
      return;
    }
    let rafId = 0;
    const start = performance.now();
    const duration = 950;
    const tick = (now: number) => {
      const progress = Math.min(1, (now - start) / duration);
      const eased = 1 - Math.pow(1 - progress, 3);
      setVal(target * eased);
      if (progress < 1) {
        rafId = requestAnimationFrame(tick);
      }
    };
    rafId = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(rafId);
  }, [target]);

  return (
    <span className="awb-fx-count-up font-heading tabular-nums">
      {prefix}
      {val.toFixed(decimals)}
      {suffix}
    </span>
  );
}

export function SpotlightCard({
  children,
  className = "",
}: {
  children: ReactNode;
  className?: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  return (
    <div
      ref={ref}
      className={`awb-card awb-fx-spotlight-card ${className}`}
      onMouseMove={(e) => {
        const el = ref.current;
        if (!el) return;
        const rect = el.getBoundingClientRect();
        el.style.setProperty("--awb-spot-x", `${e.clientX - rect.left}px`);
        el.style.setProperty("--awb-spot-y", `${e.clientY - rect.top}px`);
        el.style.setProperty("--awb-spot-opacity", "1");
      }}
      onMouseLeave={() => {
        const el = ref.current;
        if (el) el.style.setProperty("--awb-spot-opacity", "0");
      }}
    >
      {children}
    </div>
  );
}

export function TiltedCard({
  children,
  className = "",
}: {
  children: ReactNode;
  className?: string;
}) {
  const [transform, setTransform] = useState("perspective(700px) rotateX(0deg) rotateY(0deg)");
  return (
    <div
      className={`awb-card awb-fx-tilted-card ${className}`}
      style={{ transform }}
      onMouseMove={(e) => {
        if (prefersReducedMotion()) return;
        const rect = e.currentTarget.getBoundingClientRect();
        const px = (e.clientX - rect.left) / Math.max(1, rect.width) - 0.5;
        const py = (e.clientY - rect.top) / Math.max(1, rect.height) - 0.5;
        const rx = (-py * 12).toFixed(2);
        const ry = (px * 14).toFixed(2);
        setTransform(`perspective(700px) rotateX(${rx}deg) rotateY(${ry}deg) scale3d(1.015,1.015,1.015)`);
      }}
      onMouseLeave={() => {
        setTransform("perspective(700px) rotateX(0deg) rotateY(0deg)");
      }}
    >
      {children}
    </div>
  );
}

export function AnimatedContent({
  children,
  className = "",
}: {
  children: ReactNode;
  className?: string;
}) {
  return <div className={`awb-fx-animated-content awb-fx-in ${className}`}>{children}</div>;
}

export function AuroraBackdrop({
  children,
  className = "",
}: {
  children?: ReactNode;
  className?: string;
}) {
  return (
    <div className={`awb-fx-bg-host awb-fx-aurora ${className}`}>
      <div className="awb-fx-aurora-layer" aria-hidden="true" />
      <div className="relative z-10">{children}</div>
    </div>
  );
}

export function DotGridBackdrop({
  children,
  className = "",
}: {
  children?: ReactNode;
  className?: string;
}) {
  const hostRef = useRef<HTMLDivElement>(null);
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    const host = hostRef.current;
    if (!canvas || !host) return;
    const ctx = canvas.getContext("2d");
    if (!ctx) return;

    let pointerX = -9999;
    let pointerY = -9999;
    let rafId = 0;

    const resize = () => {
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      const w = host.clientWidth || 320;
      const h = host.clientHeight || 160;
      canvas.width = Math.floor(w * dpr);
      canvas.height = Math.floor(h * dpr);
      canvas.style.width = `${w}px`;
      canvas.style.height = `${h}px`;
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    };

    const draw = () => {
      const w = host.clientWidth || 320;
      const h = host.clientHeight || 160;
      ctx.clearRect(0, 0, w, h);
      const primary =
        getComputedStyle(host).getPropertyValue("--awb-primary").trim() || "#2563EB";
      const muted =
        getComputedStyle(host).getPropertyValue("--awb-muted").trim() || "#94A3B8";
      const step = 18;
      for (let x = step / 2; x < w; x += step) {
        for (let y = step / 2; y < h; y += step) {
          const dx = x - pointerX;
          const dy = y - pointerY;
          const dist = Math.hypot(dx, dy);
          const near = Math.max(0, 1 - dist / 90);
          ctx.beginPath();
          ctx.arc(x, y, 1.35 + near * 2.1, 0, Math.PI * 2);
          ctx.fillStyle = near > 0.15 ? primary : muted;
          ctx.globalAlpha = 0.28 + near * 0.65;
          ctx.fill();
        }
      }
      ctx.globalAlpha = 1;
    };

    const scheduleDraw = () => {
      cancelAnimationFrame(rafId);
      rafId = requestAnimationFrame(draw);
    };

    resize();
    draw();

    const onMove = (e: MouseEvent) => {
      const rect = host.getBoundingClientRect();
      pointerX = e.clientX - rect.left;
      pointerY = e.clientY - rect.top;
      scheduleDraw();
    };
    const onLeave = () => {
      pointerX = -9999;
      pointerY = -9999;
      scheduleDraw();
    };

    const onResize = () => {
      resize();
      scheduleDraw();
    };
    host.addEventListener("mousemove", onMove);
    host.addEventListener("mouseleave", onLeave);
    window.addEventListener("resize", onResize);
    return () => {
      cancelAnimationFrame(rafId);
      host.removeEventListener("mousemove", onMove);
      host.removeEventListener("mouseleave", onLeave);
      window.removeEventListener("resize", onResize);
    };
  }, []);

  return (
    <div ref={hostRef} className={`awb-fx-bg-host ${className}`}>
      <canvas ref={canvasRef} className="awb-fx-dotgrid-canvas" aria-hidden="true" />
      <div className="relative z-10">{children}</div>
    </div>
  );
}

export interface PreviewEntry {
  descriptor: ReactBitDescriptor;
  renderPreview: (replayKey: number) => ReactNode;
}

function PreviewDemoShell({ effectId, replayKey }: { effectId: ReactBitEffectId; replayKey: number }) {
  switch (effectId) {
    case "blur-text":
      return (
        <h2 key={replayKey} className="font-heading text-2xl font-extrabold text-awb-text text-center">
          <BlurText text="Interfaces editoriales con precisión" />
        </h2>
      );
    case "split-text":
      return (
        <h2 key={replayKey} className="font-heading text-2xl font-extrabold text-awb-text text-center">
          <SplitText text="Arquitectura modular en la nube" />
        </h2>
      );
    case "shiny-text":
      return (
        <div className="text-center">
          <span className="awb-eyebrow text-sm px-4 py-1.5">
            <ShinyText text="DISPONIBLE EN PRODUCCIÓN · $0/MES" />
          </span>
        </div>
      );
    case "gradient-text":
      return (
        <h2 className="font-heading text-2xl font-extrabold text-center">
          <GradientText text="Inferencia Dual & Edge Serverless" />
        </h2>
      );
    case "count-up":
      return (
        <div key={replayKey} className="awb-kpi-card text-center px-6 py-4">
          <div className="text-3xl font-extrabold text-awb-primary">
            <CountUp target={99.9} suffix="%" decimals={1} />
          </div>
          <div className="awb-kpi-label mt-1">Uptime Edge SLA</div>
        </div>
      );
    case "spotlight-card":
      return (
        <SpotlightCard className="max-w-xs w-full">
          <div className="text-xs font-bold uppercase tracking-wider text-awb-accent mb-1">
            SpotlightCard
          </div>
          <div className="font-heading text-base font-bold text-awb-text">
            Pasa el ratón por encima
          </div>
          <p className="text-xs text-awb-muted mt-1">
            Halo radial dinámico en tiempo real usando los tokens del tema.
          </p>
        </SpotlightCard>
      );
    case "tilted-card":
      return (
        <TiltedCard className="max-w-xs w-full">
          <div className="text-xs font-bold uppercase tracking-wider text-awb-primary mb-1">
            TiltedCard 3D
          </div>
          <div className="font-heading text-base font-bold text-awb-text">
            Inclinación interactiva
          </div>
          <p className="text-xs text-awb-muted mt-1">
            Perspectiva 3D reactiva al puntero con retorno suave.
          </p>
        </TiltedCard>
      );
    case "animated-content":
      return (
        <AnimatedContent key={replayKey} className="awb-card max-w-xs w-full">
          <div className="font-heading text-base font-bold text-awb-text">
            AnimatedContent
          </div>
          <p className="text-xs text-awb-muted mt-1">
            Entrada progresiva suave al aparecer en pantalla.
          </p>
        </AnimatedContent>
      );
    case "aurora":
      return (
        <AuroraBackdrop className="w-full rounded-xl border border-awb-border p-6 text-center">
          <div className="font-heading text-lg font-bold text-awb-text">Aurora Backdrop</div>
          <div className="text-xs text-awb-muted mt-1">
            Degradado orgánico continuo con --awb-primary y --awb-accent
          </div>
        </AuroraBackdrop>
      );
    case "dot-grid":
      return (
        <DotGridBackdrop className="w-full rounded-xl border border-awb-border p-6 text-center">
          <div className="font-heading text-lg font-bold text-awb-text">DotGrid Canvas 2D</div>
          <div className="text-xs text-awb-muted mt-1">
            Mueve el puntero para iluminar la malla de puntos
          </div>
        </DotGridBackdrop>
      );
  }
}

export const REACTBITS_REGISTRY: Record<ReactBitEffectId, PreviewEntry> =
  Object.fromEntries(
    REACTBITS_CATALOG.map((descriptor) => [
      descriptor.id,
      {
        descriptor,
        renderPreview: (replayKey: number) => (
          <PreviewDemoShell effectId={descriptor.id} replayKey={replayKey} />
        ),
      },
    ]),
  ) as Record<ReactBitEffectId, PreviewEntry>;

export function resolvePreviewEffect(rawId: string | null | undefined): PreviewEntry {
  const clean = (rawId ?? "").trim().toLowerCase() as ReactBitEffectId;
  return REACTBITS_REGISTRY[clean] ?? REACTBITS_REGISTRY["blur-text"];
}
