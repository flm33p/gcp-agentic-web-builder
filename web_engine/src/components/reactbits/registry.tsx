import type { ReactNode } from "react";
import { useEffect, useMemo, useRef, useState } from "react";

export type ReactBitCategory = "text" | "card" | "background";
export type ReactBitEffectId =
  | "blur-text"
  | "split-text"
  | "shiny-text"
  | "gradient-text"
  | "count-up"
  | "decrypted-text"
  | "glitch-text"
  | "rotating-text"
  | "spotlight-card"
  | "tilted-card"
  | "animated-content"
  | "glare-hover"
  | "star-border"
  | "magnet"
  | "aurora"
  | "dot-grid"
  | "squares"
  | "particles"
  | "variable-proximity"
  | "text-type"
  | "click-spark"
  | "border-beam"
  | "waves";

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
  {
    id: "decrypted-text",
    name: "DecryptedText",
    category: "text",
    attrName: "data-awb-fx",
    replayable: true,
    hintEs: "Decodificación carácter a carácter al aparecer o pasar el cursor",
    hintEn: "Scramble character decode reveal on entry or hover",
  },
  {
    id: "glitch-text",
    name: "GlitchText",
    category: "text",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Desfase cromático sutil con --awb-primary y --awb-accent",
    hintEn: "Subtle chromatic split glitch using theme tokens",
  },
  {
    id: "rotating-text",
    name: "RotatingText",
    category: "text",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Rotación vertical continua entre frases separadas por '|'",
    hintEn: "Smooth vertical cycle across '|'-separated phrases",
  },
  {
    id: "glare-hover",
    name: "GlareHover",
    category: "card",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Pasa el cursor para ver el destello diagonal especular",
    hintEn: "Hover over card to sweep a diagonal glass glare",
  },
  {
    id: "star-border",
    name: "StarBorder",
    category: "card",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Haz luminoso continuo recorriendo el perímetro de la tarjeta",
    hintEn: "Continuous luminous beam orbiting the card border",
  },
  {
    id: "magnet",
    name: "Magnet",
    category: "card",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Mueve el cursor cerca del elemento para sentir el efecto magnético",
    hintEn: "Move pointer near element for subtle magnetic pull",
  },
  {
    id: "squares",
    name: "Squares",
    category: "background",
    attrName: "data-awb-bg",
    replayable: false,
    hintEs: "Cuadrícula Canvas 2D animada que resalta la celda activa",
    hintEn: "Drifting 2D square grid highlighting hovered cell",
  },
  {
    id: "particles",
    name: "Particles",
    category: "background",
    attrName: "data-awb-bg",
    replayable: false,
    hintEs: "Partículas ambientales en Canvas 2D reactivas al cursor",
    hintEn: "Ambient 2D canvas particles reacting to pointer",
  },
  {
    id: "variable-proximity",
    name: "VariableProximity",
    category: "text",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Mueve el cursor cerca del texto para variar el peso tipográfico",
    hintEn: "Move pointer near text to morph variable font weight",
  },
  {
    id: "text-type",
    name: "TextType",
    category: "text",
    attrName: "data-awb-fx",
    replayable: true,
    hintEs: "Efecto máquina de escribir con cursor parpadeante",
    hintEn: "Typewriter animation with blinking accent cursor",
  },
  {
    id: "click-spark",
    name: "ClickSpark",
    category: "card",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Haz clic en el botón o tarjeta para ver las chispas radiales",
    hintEn: "Click the button or card to emit radial sparks",
  },
  {
    id: "border-beam",
    name: "BorderBeam",
    category: "card",
    attrName: "data-awb-fx",
    replayable: false,
    hintEs: "Haz fino luminoso recorriendo el borde de la tarjeta",
    hintEn: "Minimalist luminous beam gliding along the card border",
  },
  {
    id: "waves",
    name: "Waves",
    category: "background",
    attrName: "data-awb-bg",
    replayable: false,
    hintEs: "Mueve el puntero sobre las ondas topográficas en Canvas 2D",
    hintEn: "Move pointer across lightweight 2D canvas topographic waves",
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

const SCRAMBLE_GLYPHS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%*";

export function DecryptedText({
  text,
  className = "",
}: {
  text: string;
  className?: string;
}) {
  const [rendered, setRendered] = useState(text);
  const [nonce, setNonce] = useState(0);

  useEffect(() => {
    if (prefersReducedMotion()) {
      setRendered(text);
      return;
    }
    let step = 0;
    const total = Math.max(8, text.length);
    const id = window.setInterval(() => {
      step += 1;
      const next = text
        .split("")
        .map((ch, idx) => {
          if (ch === " ") return " ";
          if (idx < (step / total) * text.length) return ch;
          return SCRAMBLE_GLYPHS[(idx + step * 3) % SCRAMBLE_GLYPHS.length];
        })
        .join("");
      setRendered(next);
      if (step >= total) {
        setRendered(text);
        window.clearInterval(id);
      }
    }, 32);
    return () => window.clearInterval(id);
  }, [text, nonce]);

  return (
    <span
      className={`awb-fx-decrypted-text font-mono ${className}`}
      onMouseEnter={() => setNonce((n) => n + 1)}
    >
      {rendered}
    </span>
  );
}

export function GlitchText({
  text,
  className = "",
}: {
  text: string;
  className?: string;
}) {
  return (
    <span className={`awb-fx-glitch-text ${className}`} data-text={text}>
      {text}
    </span>
  );
}

export function RotatingText({
  phrases,
  className = "",
}: {
  phrases: string[];
  className?: string;
}) {
  const safe = phrases.length > 0 ? phrases : ["Serverless"];
  const [index, setIndex] = useState(0);

  useEffect(() => {
    if (prefersReducedMotion() || safe.length <= 1) return;
    const id = window.setInterval(() => {
      setIndex((prev) => (prev + 1) % safe.length);
    }, 2200);
    return () => window.clearInterval(id);
  }, [safe.length]);

  return (
    <span className={`awb-fx-rotating-text ${className}`}>
      <span key={index} className="awb-fx-rotating-word">
        {safe[index]}
      </span>
    </span>
  );
}

export function GlareHover({
  children,
  className = "",
}: {
  children: ReactNode;
  className?: string;
}) {
  return <div className={`awb-card awb-fx-glare-hover ${className}`}>{children}</div>;
}

export function StarBorder({
  children,
  className = "",
}: {
  children: ReactNode;
  className?: string;
}) {
  return (
    <div className={`awb-fx-star-border ${className}`}>
      <div className="awb-fx-star-border-inner awb-card">{children}</div>
    </div>
  );
}

export function Magnet({
  children,
  className = "",
}: {
  children: ReactNode;
  className?: string;
}) {
  const [offset, setOffset] = useState({ x: 0, y: 0 });
  return (
    <div
      className={`awb-fx-magnet ${className}`}
      style={{ transform: `translate3d(${offset.x}px, ${offset.y}px, 0)` }}
      onMouseMove={(e) => {
        if (prefersReducedMotion()) return;
        const rect = e.currentTarget.getBoundingClientRect();
        const dx = (e.clientX - (rect.left + rect.width / 2)) * 0.22;
        const dy = (e.clientY - (rect.top + rect.height / 2)) * 0.22;
        setOffset({
          x: Math.max(-14, Math.min(14, dx)),
          y: Math.max(-10, Math.min(10, dy)),
        });
      }}
      onMouseLeave={() => setOffset({ x: 0, y: 0 })}
    >
      {children}
    </div>
  );
}

export function SquaresBackdrop({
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
    let offset = 0;
    let rafId = 0;
    const reduced = prefersReducedMotion();

    const draw = () => {
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      const w = host.clientWidth || 320;
      const h = host.clientHeight || 160;
      if (canvas.width !== Math.floor(w * dpr) || canvas.height !== Math.floor(h * dpr)) {
        canvas.width = Math.floor(w * dpr);
        canvas.height = Math.floor(h * dpr);
        canvas.style.width = `${w}px`;
        canvas.style.height = `${h}px`;
      }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, w, h);

      const primary = getComputedStyle(host).getPropertyValue("--awb-primary").trim() || "#2563EB";
      const border = getComputedStyle(host).getPropertyValue("--awb-border").trim() || "#334155";
      const size = 28;
      if (!reduced) {
        offset = (offset + 0.28) % size;
      }

      for (let x = -size + offset; x < w + size; x += size) {
        for (let y = -size + offset; y < h + size; y += size) {
          const hovered =
            pointerX >= x && pointerX <= x + size && pointerY >= y && pointerY <= y + size;
          if (hovered) {
            ctx.fillStyle = primary;
            ctx.globalAlpha = 0.22;
            ctx.fillRect(x, y, size, size);
          }
          ctx.strokeStyle = hovered ? primary : border;
          ctx.globalAlpha = hovered ? 0.6 : 0.26;
          ctx.lineWidth = 1;
          ctx.strokeRect(x, y, size, size);
        }
      }
      ctx.globalAlpha = 1;
      if (!reduced) {
        rafId = requestAnimationFrame(draw);
      }
    };

    rafId = requestAnimationFrame(draw);
    const onMove = (e: MouseEvent) => {
      const rect = host.getBoundingClientRect();
      pointerX = e.clientX - rect.left;
      pointerY = e.clientY - rect.top;
      if (reduced) draw();
    };
    const onLeave = () => {
      pointerX = -9999;
      pointerY = -9999;
      if (reduced) draw();
    };
    host.addEventListener("mousemove", onMove);
    host.addEventListener("mouseleave", onLeave);
    return () => {
      cancelAnimationFrame(rafId);
      host.removeEventListener("mousemove", onMove);
      host.removeEventListener("mouseleave", onLeave);
    };
  }, []);

  return (
    <div ref={hostRef} className={`awb-fx-bg-host ${className}`}>
      <canvas ref={canvasRef} className="awb-fx-squares-canvas" aria-hidden="true" />
      <div className="relative z-10">{children}</div>
    </div>
  );
}

export function ParticlesBackdrop({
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

    const reduced = prefersReducedMotion();
    let pointerX = -9999;
    let pointerY = -9999;
    let rafId = 0;

    const pts = Array.from({ length: 24 }, (_, idx) => ({
      x: ((idx * 53) % 100) / 100,
      y: ((idx * 37 + 19) % 100) / 100,
      vx: (((idx % 5) - 2) * 0.00055) || 0.0004,
      vy: ((((idx + 2) % 5) - 2) * 0.00045) || -0.00035,
      r: 1.5 + (idx % 3) * 0.85,
      accent: idx % 3 === 0,
    }));

    const draw = () => {
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      const w = host.clientWidth || 320;
      const h = host.clientHeight || 160;
      if (canvas.width !== Math.floor(w * dpr) || canvas.height !== Math.floor(h * dpr)) {
        canvas.width = Math.floor(w * dpr);
        canvas.height = Math.floor(h * dpr);
        canvas.style.width = `${w}px`;
        canvas.style.height = `${h}px`;
      }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, w, h);

      const primary = getComputedStyle(host).getPropertyValue("--awb-primary").trim() || "#2563EB";
      const accent = getComputedStyle(host).getPropertyValue("--awb-accent").trim() || "#10B981";

      for (const p of pts) {
        if (!reduced) {
          p.x = (p.x + p.vx + 1) % 1;
          p.y = (p.y + p.vy + 1) % 1;
        }
        let cx = p.x * w;
        let cy = p.y * h;
        const dx = cx - pointerX;
        const dy = cy - pointerY;
        const dist = Math.hypot(dx, dy);
        if (!reduced && dist > 1 && dist < 95) {
          const push = (1 - dist / 95) * 10;
          cx += (dx / dist) * push;
          cy += (dy / dist) * push;
        }
        ctx.beginPath();
        ctx.arc(cx, cy, p.r, 0, Math.PI * 2);
        ctx.fillStyle = p.accent ? accent : primary;
        ctx.globalAlpha = 0.52;
        ctx.fill();
      }
      ctx.globalAlpha = 1;
      if (!reduced) {
        rafId = requestAnimationFrame(draw);
      }
    };

    rafId = requestAnimationFrame(draw);
    const onMove = (e: MouseEvent) => {
      const rect = host.getBoundingClientRect();
      pointerX = e.clientX - rect.left;
      pointerY = e.clientY - rect.top;
    };
    const onLeave = () => {
      pointerX = -9999;
      pointerY = -9999;
    };
    host.addEventListener("mousemove", onMove);
    host.addEventListener("mouseleave", onLeave);
    return () => {
      cancelAnimationFrame(rafId);
      host.removeEventListener("mousemove", onMove);
      host.removeEventListener("mouseleave", onLeave);
    };
  }, []);

  return (
    <div ref={hostRef} className={`awb-fx-bg-host ${className}`}>
      <canvas ref={canvasRef} className="awb-fx-particles-canvas" aria-hidden="true" />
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
    case "decrypted-text":
      return (
        <h2 key={replayKey} className="text-xl font-bold text-awb-text text-center">
          <DecryptedText text="EDGE SERVERLESS · ZERO COST" />
        </h2>
      );
    case "glitch-text":
      return (
        <h2 className="font-heading text-2xl font-extrabold text-awb-text text-center">
          <GlitchText text="SYSTEM 1 · FAST EVAL" />
        </h2>
      );
    case "rotating-text":
      return (
        <h2 className="font-heading text-2xl font-extrabold text-awb-text text-center">
          <span>Web </span>
          <RotatingText phrases={["Rápida", "Serverless", "$0/mes"]} className="text-awb-primary" />
        </h2>
      );
    case "glare-hover":
      return (
        <GlareHover className="max-w-xs w-full">
          <div className="text-xs font-bold uppercase tracking-wider text-awb-accent mb-1">
            GlareHover
          </div>
          <div className="font-heading text-base font-bold text-awb-text">
            Reflejo especular al pasar el ratón
          </div>
          <p className="text-xs text-awb-muted mt-1">
            Barrido diagonal limpio sobre tarjetas o botones CTA.
          </p>
        </GlareHover>
      );
    case "star-border":
      return (
        <StarBorder className="max-w-xs w-full">
          <div className="text-xs font-bold uppercase tracking-wider text-awb-primary mb-1">
            StarBorder
          </div>
          <div className="font-heading text-base font-bold text-awb-text">
            Borde orbital luminoso
          </div>
          <p className="text-xs text-awb-muted mt-1">
            Haz cónico animado con los colores primarios del tema.
          </p>
        </StarBorder>
      );
    case "magnet":
      return (
        <Magnet>
          <span className="inline-flex items-center gap-2 rounded-xl border border-awb-primary bg-awb-surface px-5 py-2.5 text-sm font-bold text-awb-text shadow-sm">
            Atracción Magnética →
          </span>
        </Magnet>
      );
    case "squares":
      return (
        <SquaresBackdrop className="w-full rounded-xl border border-awb-border p-6 text-center">
          <div className="font-heading text-lg font-bold text-awb-text">Squares Grid 2D</div>
          <div className="text-xs text-awb-muted mt-1">
            Mueve el puntero para resaltar celdas en movimiento
          </div>
        </SquaresBackdrop>
      );
    case "particles":
      return (
        <ParticlesBackdrop className="w-full rounded-xl border border-awb-border p-6 text-center">
          <div className="font-heading text-lg font-bold text-awb-text">Particles Canvas 2D</div>
          <div className="text-xs text-awb-muted mt-1">
            Partículas ambientales ligeras que esquivan el cursor
          </div>
        </ParticlesBackdrop>
      );
    case "variable-proximity":
      return <VariableProximityPreview text="Platform & Cloud Engineer" />;
    case "text-type":
      return <TextTypePreview key={replayKey} phrases={["Cloud Native", "Terraform IaC", "Kubernetes"]} />;
    case "click-spark":
      return <ClickSparkPreview />;
    case "border-beam":
      return (
        <div className="awb-fx-border-beam max-w-xs w-full rounded-xl border border-awb-border bg-awb-surface p-5">
          <div className="text-xs font-bold uppercase tracking-wider text-awb-primary mb-1">
            BorderBeam
          </div>
          <div className="font-heading text-base font-bold text-awb-text">
            Contorno luminoso minimalista
          </div>
          <p className="text-xs text-awb-muted mt-1">
            Destaca tarjetas clave sin ruido visual excesivo.
          </p>
        </div>
      );
    case "waves":
      return <WavesBackdropPreview />;
  }
}

function VariableProximityPreview({ text }: { text: string }) {
  const containerRef = useRef<HTMLDivElement>(null);
  const [weights, setWeights] = useState<number[]>(() => text.split("").map(() => 450));
  const chars = useMemo(() => text.split(""), [text]);
  return (
    <div
      ref={containerRef}
      onMouseMove={(e) => {
        const spans = containerRef.current?.querySelectorAll<HTMLSpanElement>("[data-vp-char]");
        if (!spans) return;
        const next: number[] = [];
        spans.forEach((span) => {
          const r = span.getBoundingClientRect();
          const dist = Math.hypot(e.clientX - (r.left + r.width / 2), e.clientY - (r.top + r.height / 2));
          const t = Math.max(0, 1 - dist / 120);
          next.push(Math.round(450 + t * t * 450));
        });
        setWeights(next);
      }}
      onMouseLeave={() => setWeights(chars.map(() => 450))}
      className="cursor-default select-none font-heading text-2xl text-center text-awb-text py-2"
    >
      {chars.map((ch, idx) => (
        <span
          key={idx}
          data-vp-char="1"
          className="awb-fx-var-char"
          style={{
            fontWeight: weights[idx] ?? 450,
            fontVariationSettings: `'wght' ${weights[idx] ?? 450}`,
          }}
        >
          {ch === " " ? "\u00A0" : ch}
        </span>
      ))}
    </div>
  );
}

function TextTypePreview({ phrases }: { phrases: string[] }) {
  const [display, setDisplay] = useState("");
  useEffect(() => {
    let pIdx = 0;
    let cIdx = 0;
    let del = false;
    let timer = 0;
    const step = () => {
      const target = phrases[pIdx];
      if (!del) {
        cIdx += 1;
        setDisplay(target.slice(0, cIdx));
        if (cIdx >= target.length) {
          del = true;
          timer = window.setTimeout(step, 1100);
          return;
        }
        timer = window.setTimeout(step, 60);
      } else {
        cIdx -= 1;
        setDisplay(target.slice(0, Math.max(0, cIdx)));
        if (cIdx <= 0) {
          del = false;
          pIdx = (pIdx + 1) % phrases.length;
          timer = window.setTimeout(step, 260);
          return;
        }
        timer = window.setTimeout(step, 34);
      }
    };
    timer = window.setTimeout(step, 140);
    return () => window.clearTimeout(timer);
  }, [phrases]);
  return (
    <h2 className="font-heading text-2xl font-extrabold text-awb-text text-center">
      <span>Stack: </span>
      <span className="awb-fx-text-type text-awb-primary">
        {display}
        <span className="awb-fx-type-cursor" aria-hidden="true" />
      </span>
    </h2>
  );
}

function ClickSparkPreview() {
  const [clicks, setClicks] = useState(0);
  return (
    <button
      type="button"
      onClick={(e) => {
        setClicks((c) => c + 1);
        const primary = getComputedStyle(e.currentTarget).getPropertyValue("--awb-primary").trim() || "#2563EB";
        const accent = getComputedStyle(e.currentTarget).getPropertyValue("--awb-accent").trim() || "#10B981";
        for (let i = 0; i < 8; i += 1) {
          const dot = document.createElement("span");
          dot.className = "awb-fx-click-spark-dot";
          dot.style.left = `${e.clientX - 3}px`;
          dot.style.top = `${e.clientY - 3}px`;
          dot.style.backgroundColor = i % 2 === 0 ? primary : accent;
          document.body.appendChild(dot);
          const a = (Math.PI * 2 * i) / 8;
          dot.animate(
            [
              { transform: "translate(0,0) scale(1)", opacity: 0.95 },
              { transform: `translate(${Math.cos(a) * 28}px, ${Math.sin(a) * 28}px) scale(0.15)`, opacity: 0 },
            ],
            { duration: 380, easing: "cubic-bezier(0.22,1,0.36,1)", fill: "forwards" },
          );
          window.setTimeout(() => dot.remove(), 410);
        }
      }}
      className="rounded-xl border border-awb-primary bg-awb-surface px-5 py-2.5 text-sm font-bold text-awb-text shadow-sm transition active:scale-95"
    >
      Haz clic para chispas ({clicks})
    </button>
  );
}

function WavesBackdropPreview() {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    if (!ctx) return;
    let phase = 0;
    let raf = 0;
    const render = () => {
      const w = canvas.clientWidth || 320;
      const h = canvas.clientHeight || 120;
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      if (canvas.width !== Math.floor(w * dpr) || canvas.height !== Math.floor(h * dpr)) {
        canvas.width = Math.floor(w * dpr);
        canvas.height = Math.floor(h * dpr);
      }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, w, h);
      const primary = getComputedStyle(canvas).getPropertyValue("--awb-primary").trim() || "#2563EB";
      ctx.strokeStyle = primary;
      ctx.lineWidth = 1.2;
      for (let r = 0; r < 6; r += 1) {
        const y0 = ((r + 1) / 7) * h;
        ctx.beginPath();
        ctx.globalAlpha = 0.22;
        for (let x = 0; x <= w; x += 10) {
          const y = y0 + Math.sin(x * 0.02 + phase + r * 0.7) * 8;
          if (x === 0) ctx.moveTo(x, y);
          else ctx.lineTo(x, y);
        }
        ctx.stroke();
      }
      ctx.globalAlpha = 1;
      phase += 0.025;
      raf = requestAnimationFrame(render);
    };
    raf = requestAnimationFrame(render);
    return () => cancelAnimationFrame(raf);
  }, []);
  return (
    <div className="relative w-full overflow-hidden rounded-xl border border-awb-border bg-awb-surface p-6 text-center">
      <canvas ref={canvasRef} className="pointer-events-none absolute inset-0 h-full w-full" aria-hidden="true" />
      <div className="relative z-10 font-heading text-lg font-bold text-awb-text">Waves Canvas 2D</div>
      <div className="relative z-10 text-xs text-awb-muted mt-1">
        Ondas topográficas ligeras tintadas con --awb-primary
      </div>
    </div>
  );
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
