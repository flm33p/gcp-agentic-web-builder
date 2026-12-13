import { useEffect, type DependencyList, type RefObject } from "react";
import { prefersReducedMotion } from "./registry.tsx";

const NUMBER_TOKEN_RE = /^([^0-9-]*)(-?\d+(?:[.,]\d+)?)(.*)$/;
const SCRAMBLE_GLYPHS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%*";

function animateDecryptedText(el: HTMLElement): () => void {
  const original = (el.dataset.awbFxOrig ?? el.textContent ?? "").trim();
  el.dataset.awbFxOrig = original;
  if (!original || prefersReducedMotion() || el.children.length > 0) {
    return () => {};
  }
  let step = 0;
  const total = Math.min(10, Math.max(6, Math.ceil(original.length / 3)));
  const intervalId = window.setInterval(() => {
    step += 1;
    const next = original
      .split("")
      .map((ch, idx) => {
        if (ch === " ") return " ";
        if (idx < (step / total) * original.length) return ch;
        return SCRAMBLE_GLYPHS[(idx + step * 3) % SCRAMBLE_GLYPHS.length];
      })
      .join("");
    el.textContent = next;
    if (step >= total) {
      el.textContent = original;
      window.clearInterval(intervalId);
    }
  }, 22);
  return () => {
    window.clearInterval(intervalId);
    el.textContent = original;
  };
}

function splitWordsIntoSpans(el: HTMLElement, spanClass: string, stepMs: number): void {
  if (el.dataset.awbFxSplitDone === "true") return;
  const text = (el.textContent ?? "").trim();
  if (!text || el.children.length > 0) {
    // Preserve nested markup safely if element already contains child tags
    el.dataset.awbFxSplitDone = "true";
    return;
  }
  const words = text.split(/\s+/);
  el.textContent = "";
  words.forEach((word, idx) => {
    const span = document.createElement("span");
    span.className = spanClass;
    span.style.animationDelay = `${idx * stepMs}ms`;
    span.textContent = idx < words.length - 1 ? `${word}\u00A0` : word;
    el.appendChild(span);
  });
  el.dataset.awbFxSplitDone = "true";
}

function animateCountUp(el: HTMLElement): void {
  if (el.dataset.awbFxCountDone === "true") return;
  const raw = (el.dataset.awbFxOrig ?? el.textContent ?? "").trim();
  el.dataset.awbFxOrig = raw;
  const match = raw.match(NUMBER_TOKEN_RE);
  if (!match) return;
  const [, prefix, numRaw, suffix] = match;
  const hasComma = numRaw.includes(",");
  const normalized = numRaw.replace(",", ".");
  const target = Number.parseFloat(normalized);
  if (!Number.isFinite(target)) return;
  const decMatch = normalized.split(".")[1];
  const decimals = decMatch ? decMatch.length : 0;

  if (prefersReducedMotion()) {
    el.dataset.awbFxCountDone = "true";
    return;
  }

  el.dataset.awbFxCountDone = "true";
  const start = performance.now();
  const duration = 900;
  const step = (now: number) => {
    const progress = Math.min(1, (now - start) / duration);
    const eased = 1 - Math.pow(1 - progress, 3);
    const val = (target * eased).toFixed(decimals);
    el.textContent = `${prefix}${hasComma ? val.replace(".", ",") : val}${suffix}`;
    if (progress < 1) {
      requestAnimationFrame(step);
    } else {
      el.textContent = raw;
    }
  };
  requestAnimationFrame(step);
}

/**
 * Hydrates declarative `data-awb-fx` and `data-awb-bg` attributes inside sanitized
 * `free_html` blocks without allowing arbitrary inline scripts.
 */
export function useReactBitsEnhancer(
  containerRef: RefObject<HTMLElement | null>,
  deps: DependencyList,
): void {
  useEffect(() => {
    const root = containerRef.current;
    if (!root || typeof window === "undefined") return;

    const cleanups: Array<() => void> = [];
    const reduced = prefersReducedMotion();

    const isInOrAboveViewport = (el: HTMLElement): boolean => {
      const rect = el.getBoundingClientRect();
      return rect.height > 0 && rect.top <= window.innerHeight * 0.98;
    };

    // 1. Word-level & reveal effects via IntersectionObserver + viewport failsafe
    const revealEls = Array.from(
      root.querySelectorAll<HTMLElement>(
        '[data-awb-fx="blur-text"], [data-awb-fx="split-text"], [data-awb-fx="count-up"], [data-awb-fx="animated-content"], [data-awb-fx="decrypted-text"]',
      ),
    );
    const triggerReveal = (el: HTMLElement) => {
      const fx = el.dataset.awbFx;
      if (fx === "blur-text") {
        el.classList.add("awb-fx-blur-text");
        if (!reduced) splitWordsIntoSpans(el, "awb-fx-word", 65);
        el.classList.add("awb-fx-in");
      } else if (fx === "split-text") {
        el.classList.add("awb-fx-split-text");
        if (!reduced) splitWordsIntoSpans(el, "awb-fx-split-word", 55);
        el.classList.add("awb-fx-in");
      } else if (fx === "count-up") {
        animateCountUp(el);
      } else if (fx === "animated-content") {
        el.classList.add("awb-fx-animated-content", "awb-fx-in");
      } else if (fx === "decrypted-text") {
        el.classList.add("awb-fx-decrypted-text");
        const stop = animateDecryptedText(el);
        cleanups.push(stop);
      }
    };

    if (typeof IntersectionObserver !== "undefined" && !reduced) {
      const pending = new Set<HTMLElement>();
      const observer = new IntersectionObserver(
        (entries) => {
          for (const entry of entries) {
            if (entry.isIntersecting) {
              const target = entry.target as HTMLElement;
              triggerReveal(target);
              pending.delete(target);
              observer.unobserve(target);
            }
          }
        },
        { threshold: 0.01, rootMargin: "0px 0px 40px 0px" },
      );

      for (const el of revealEls) {
        if (el.dataset.awbFx === "animated-content" && el.classList.contains("awb-fx-in")) {
          continue;
        }
        if (isInOrAboveViewport(el)) {
          triggerReveal(el);
          continue;
        }
        if (el.dataset.awbFx === "animated-content") {
          el.classList.add("awb-fx-animated-content");
        }
        pending.add(el);
        observer.observe(el);
      }

      const checkPending = () => {
        if (pending.size === 0) return;
        for (const el of Array.from(pending)) {
          const rect = el.getBoundingClientRect();
          if (rect.top <= window.innerHeight + 40) {
            triggerReveal(el);
            pending.delete(el);
            observer.unobserve(el);
          }
        }
        if (pending.size === 0) {
          window.removeEventListener("scroll", checkPending);
          window.removeEventListener("resize", checkPending);
        }
      };

      if (pending.size > 0) {
        window.addEventListener("scroll", checkPending, { passive: true });
        window.addEventListener("resize", checkPending, { passive: true });
      }

      cleanups.push(() => {
        observer.disconnect();
        window.removeEventListener("scroll", checkPending);
        window.removeEventListener("resize", checkPending);
      });
    } else {
      revealEls.forEach(triggerReveal);
    }

    // 2. Continuous text CSS & rotating effects
    root.querySelectorAll<HTMLElement>('[data-awb-fx="shiny-text"]').forEach((el) => {
      el.classList.add("awb-fx-shiny-text");
    });
    root.querySelectorAll<HTMLElement>('[data-awb-fx="gradient-text"]').forEach((el) => {
      el.classList.add("awb-fx-gradient-text");
    });
    root.querySelectorAll<HTMLElement>('[data-awb-fx="glitch-text"]').forEach((el) => {
      el.classList.add("awb-fx-glitch-text");
    });
    root.querySelectorAll<HTMLElement>('[data-awb-fx="rotating-text"]').forEach((el) => {
      const raw = (el.dataset.awbFxOrig ?? el.textContent ?? "").trim();
      el.dataset.awbFxOrig = raw;
      const parts = raw
        .split("|")
        .map((p) => p.trim())
        .filter(Boolean);
      if (parts.length < 2) return;
      el.classList.add("awb-fx-rotating-text");
      if (reduced) {
        el.textContent = parts[0];
        return;
      }
      let idx = 0;
      const renderPhrase = () => {
        el.textContent = "";
        const span = document.createElement("span");
        span.className = "awb-fx-rotating-word";
        span.textContent = parts[idx];
        el.appendChild(span);
      };
      renderPhrase();
      const timerId = window.setInterval(() => {
        idx = (idx + 1) % parts.length;
        renderPhrase();
      }, 2200);
      cleanups.push(() => {
        window.clearInterval(timerId);
        el.textContent = raw;
      });
    });

    // 3. Spotlight cards
    root.querySelectorAll<HTMLElement>('[data-awb-fx="spotlight-card"]').forEach((el) => {
      el.classList.add("awb-fx-spotlight-card");
      const onMove = (e: MouseEvent) => {
        const rect = el.getBoundingClientRect();
        el.style.setProperty("--awb-spot-x", `${e.clientX - rect.left}px`);
        el.style.setProperty("--awb-spot-y", `${e.clientY - rect.top}px`);
        el.style.setProperty("--awb-spot-opacity", "1");
      };
      const onLeave = () => {
        el.style.setProperty("--awb-spot-opacity", "0");
      };
      el.addEventListener("mousemove", onMove);
      el.addEventListener("mouseleave", onLeave);
      cleanups.push(() => {
        el.removeEventListener("mousemove", onMove);
        el.removeEventListener("mouseleave", onLeave);
      });
    });

    // 4. 3D Tilted cards
    root.querySelectorAll<HTMLElement>('[data-awb-fx="tilted-card"]').forEach((el) => {
      el.classList.add("awb-fx-tilted-card");
      if (reduced) return;
      const onMove = (e: MouseEvent) => {
        const rect = el.getBoundingClientRect();
        const px = (e.clientX - rect.left) / Math.max(1, rect.width) - 0.5;
        const py = (e.clientY - rect.top) / Math.max(1, rect.height) - 0.5;
        const rx = (-py * 10).toFixed(2);
        const ry = (px * 12).toFixed(2);
        el.style.transform = `perspective(700px) rotateX(${rx}deg) rotateY(${ry}deg) scale3d(1.01,1.01,1.01)`;
      };
      const onLeave = () => {
        el.style.transform = "";
      };
      el.addEventListener("mousemove", onMove);
      el.addEventListener("mouseleave", onLeave);
      cleanups.push(() => {
        el.removeEventListener("mousemove", onMove);
        el.removeEventListener("mouseleave", onLeave);
        el.style.transform = "";
      });
    });

    // 4b. GlareHover, StarBorder & Magnet
    root.querySelectorAll<HTMLElement>('[data-awb-fx="glare-hover"]').forEach((el) => {
      el.classList.add("awb-fx-glare-hover");
    });
    root.querySelectorAll<HTMLElement>('[data-awb-fx="star-border"]').forEach((el) => {
      el.classList.add("awb-fx-star-border-host");
    });
    root.querySelectorAll<HTMLElement>('[data-awb-fx="magnet"]').forEach((el) => {
      el.classList.add("awb-fx-magnet");
      if (reduced) return;
      const onMove = (e: MouseEvent) => {
        const rect = el.getBoundingClientRect();
        const dx = (e.clientX - (rect.left + rect.width / 2)) * 0.22;
        const dy = (e.clientY - (rect.top + rect.height / 2)) * 0.22;
        const cx = Math.max(-14, Math.min(14, dx)).toFixed(2);
        const cy = Math.max(-10, Math.min(10, dy)).toFixed(2);
        el.style.transform = `translate3d(${cx}px, ${cy}px, 0)`;
      };
      const onLeave = () => {
        el.style.transform = "";
      };
      el.addEventListener("mousemove", onMove);
      el.addEventListener("mouseleave", onLeave);
      cleanups.push(() => {
        el.removeEventListener("mousemove", onMove);
        el.removeEventListener("mouseleave", onLeave);
        el.style.transform = "";
      });
    });

    // 5. Aurora & DotGrid backgrounds
    root.querySelectorAll<HTMLElement>('[data-awb-bg="aurora"]').forEach((el) => {
      el.classList.add("awb-fx-bg-host", "awb-fx-aurora");
      if (!el.querySelector(":scope > .awb-fx-aurora-layer")) {
        const layer = document.createElement("div");
        layer.className = "awb-fx-aurora-layer";
        layer.setAttribute("aria-hidden", "true");
        el.prepend(layer);
      }
    });

    root.querySelectorAll<HTMLElement>('[data-awb-bg="dot-grid"]').forEach((el) => {
      el.classList.add("awb-fx-bg-host");
      let canvas = el.querySelector<HTMLCanvasElement>(":scope > canvas.awb-fx-dotgrid-canvas");
      if (!canvas) {
        canvas = document.createElement("canvas");
        canvas.className = "awb-fx-dotgrid-canvas";
        canvas.setAttribute("aria-hidden", "true");
        el.prepend(canvas);
      }
      const ctx = canvas.getContext("2d");
      if (!ctx) return;

      let px = -9999;
      let py = -9999;
      let raf = 0;

      const draw = () => {
        if (!canvas) return;
        const dpr = Math.min(2, window.devicePixelRatio || 1);
        const w = el.clientWidth || 320;
        const h = el.clientHeight || 200;
        if (canvas.width !== Math.floor(w * dpr) || canvas.height !== Math.floor(h * dpr)) {
          canvas.width = Math.floor(w * dpr);
          canvas.height = Math.floor(h * dpr);
          canvas.style.width = `${w}px`;
          canvas.style.height = `${h}px`;
        }
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.clearRect(0, 0, w, h);
        const primary = getComputedStyle(el).getPropertyValue("--awb-primary").trim() || "#2563EB";
        const muted = getComputedStyle(el).getPropertyValue("--awb-muted").trim() || "#94A3B8";
        const step = 22;
        for (let x = step / 2; x < w; x += step) {
          for (let y = step / 2; y < h; y += step) {
            const dist = Math.hypot(x - px, y - py);
            const near = reduced ? 0 : Math.max(0, 1 - dist / 110);
            ctx.beginPath();
            ctx.arc(x, y, 1.3 + near * 2.0, 0, Math.PI * 2);
            ctx.fillStyle = near > 0.15 ? primary : muted;
            ctx.globalAlpha = 0.22 + near * 0.55;
            ctx.fill();
          }
        }
        ctx.globalAlpha = 1;
      };

      draw();
      const onMove = (e: MouseEvent) => {
        const rect = el.getBoundingClientRect();
        px = e.clientX - rect.left;
        py = e.clientY - rect.top;
        cancelAnimationFrame(raf);
        raf = requestAnimationFrame(draw);
      };
      const onLeave = () => {
        px = -9999;
        py = -9999;
        cancelAnimationFrame(raf);
        raf = requestAnimationFrame(draw);
      };
      const onResize = () => {
        cancelAnimationFrame(raf);
        raf = requestAnimationFrame(draw);
      };

      el.addEventListener("mousemove", onMove);
      el.addEventListener("mouseleave", onLeave);
      window.addEventListener("resize", onResize);
      cleanups.push(() => {
        cancelAnimationFrame(raf);
        el.removeEventListener("mousemove", onMove);
        el.removeEventListener("mouseleave", onLeave);
        window.removeEventListener("resize", onResize);
      });
    });

    root.querySelectorAll<HTMLElement>('[data-awb-bg="squares"]').forEach((el) => {
      el.classList.add("awb-fx-bg-host");
      let canvas = el.querySelector<HTMLCanvasElement>(":scope > canvas.awb-fx-squares-canvas");
      if (!canvas) {
        canvas = document.createElement("canvas");
        canvas.className = "awb-fx-squares-canvas";
        canvas.setAttribute("aria-hidden", "true");
        el.prepend(canvas);
      }
      const ctx = canvas.getContext("2d");
      if (!ctx) return;

      let px = -9999;
      let py = -9999;
      let offset = 0;
      let raf = 0;

      const draw = () => {
        if (!canvas) return;
        const dpr = Math.min(2, window.devicePixelRatio || 1);
        const w = el.clientWidth || 320;
        const h = el.clientHeight || 200;
        if (canvas.width !== Math.floor(w * dpr) || canvas.height !== Math.floor(h * dpr)) {
          canvas.width = Math.floor(w * dpr);
          canvas.height = Math.floor(h * dpr);
          canvas.style.width = `${w}px`;
          canvas.style.height = `${h}px`;
        }
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.clearRect(0, 0, w, h);
        const primary = getComputedStyle(el).getPropertyValue("--awb-primary").trim() || "#2563EB";
        const border = getComputedStyle(el).getPropertyValue("--awb-border").trim() || "#334155";
        const size = 28;
        if (!reduced) offset = (offset + 0.28) % size;
        for (let x = -size + offset; x < w + size; x += size) {
          for (let y = -size + offset; y < h + size; y += size) {
            const hovered = px >= x && px <= x + size && py >= y && py <= y + size;
            if (hovered) {
              ctx.fillStyle = primary;
              ctx.globalAlpha = 0.22;
              ctx.fillRect(x, y, size, size);
            }
            ctx.strokeStyle = hovered ? primary : border;
            ctx.globalAlpha = hovered ? 0.58 : 0.24;
            ctx.lineWidth = 1;
            ctx.strokeRect(x, y, size, size);
          }
        }
        ctx.globalAlpha = 1;
        if (!reduced) raf = requestAnimationFrame(draw);
      };

      raf = requestAnimationFrame(draw);
      const onMove = (e: MouseEvent) => {
        const rect = el.getBoundingClientRect();
        px = e.clientX - rect.left;
        py = e.clientY - rect.top;
        if (reduced) draw();
      };
      const onLeave = () => {
        px = -9999;
        py = -9999;
        if (reduced) draw();
      };
      const onResize = () => {
        if (reduced) draw();
      };
      el.addEventListener("mousemove", onMove);
      el.addEventListener("mouseleave", onLeave);
      window.addEventListener("resize", onResize);
      cleanups.push(() => {
        cancelAnimationFrame(raf);
        el.removeEventListener("mousemove", onMove);
        el.removeEventListener("mouseleave", onLeave);
        window.removeEventListener("resize", onResize);
      });
    });

    root.querySelectorAll<HTMLElement>('[data-awb-bg="particles"]').forEach((el) => {
      el.classList.add("awb-fx-bg-host");
      let canvas = el.querySelector<HTMLCanvasElement>(":scope > canvas.awb-fx-particles-canvas");
      if (!canvas) {
        canvas = document.createElement("canvas");
        canvas.className = "awb-fx-particles-canvas";
        canvas.setAttribute("aria-hidden", "true");
        el.prepend(canvas);
      }
      const ctx = canvas.getContext("2d");
      if (!ctx) return;

      let px = -9999;
      let py = -9999;
      let raf = 0;
      const pts = Array.from({ length: 24 }, (_, idx) => ({
        x: ((idx * 53) % 100) / 100,
        y: ((idx * 37 + 19) % 100) / 100,
        vx: (((idx % 5) - 2) * 0.00055) || 0.0004,
        vy: ((((idx + 2) % 5) - 2) * 0.00045) || -0.00035,
        r: 1.5 + (idx % 3) * 0.85,
        accent: idx % 3 === 0,
      }));

      const draw = () => {
        if (!canvas) return;
        const dpr = Math.min(2, window.devicePixelRatio || 1);
        const w = el.clientWidth || 320;
        const h = el.clientHeight || 200;
        if (canvas.width !== Math.floor(w * dpr) || canvas.height !== Math.floor(h * dpr)) {
          canvas.width = Math.floor(w * dpr);
          canvas.height = Math.floor(h * dpr);
          canvas.style.width = `${w}px`;
          canvas.style.height = `${h}px`;
        }
        ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
        ctx.clearRect(0, 0, w, h);
        const primary = getComputedStyle(el).getPropertyValue("--awb-primary").trim() || "#2563EB";
        const accent = getComputedStyle(el).getPropertyValue("--awb-accent").trim() || "#10B981";
        for (const p of pts) {
          if (!reduced) {
            p.x = (p.x + p.vx + 1) % 1;
            p.y = (p.y + p.vy + 1) % 1;
          }
          let cx = p.x * w;
          let cy = p.y * h;
          const dx = cx - px;
          const dy = cy - py;
          const dist = Math.hypot(dx, dy);
          if (!reduced && dist > 1 && dist < 95) {
            const push = (1 - dist / 95) * 10;
            cx += (dx / dist) * push;
            cy += (dy / dist) * push;
          }
          ctx.beginPath();
          ctx.arc(cx, cy, p.r, 0, Math.PI * 2);
          ctx.fillStyle = p.accent ? accent : primary;
          ctx.globalAlpha = 0.5;
          ctx.fill();
        }
        ctx.globalAlpha = 1;
        if (!reduced) raf = requestAnimationFrame(draw);
      };

      raf = requestAnimationFrame(draw);
      const onMove = (e: MouseEvent) => {
        const rect = el.getBoundingClientRect();
        px = e.clientX - rect.left;
        py = e.clientY - rect.top;
      };
      const onLeave = () => {
        px = -9999;
        py = -9999;
      };
      el.addEventListener("mousemove", onMove);
      el.addEventListener("mouseleave", onLeave);
      cleanups.push(() => {
        cancelAnimationFrame(raf);
        el.removeEventListener("mousemove", onMove);
        el.removeEventListener("mouseleave", onLeave);
      });
    });

    return () => {
      for (const cleanup of cleanups) {
        cleanup();
      }
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
}
