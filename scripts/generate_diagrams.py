"""Bespoke standalone SVG architecture diagram generator & verifier.

Generates 6 distinct, high-contrast vector architecture diagrams in `docs/diagrams/`:
1. 01-system-overview-cloud.svg               (Dark Theme · 4-Tier Top-Down Flow)
2. 02-control-vs-data-plane-inference.svg     (Light Theme · Split Two-Worlds Isolation)
3. 03-agentic-harness-v4-pipeline.svg         (Light Theme · 4 Horizontal Swimlanes)
4. 04-zero-bearer-security-threat-model.svg   (Dark Theme · 4-Layer Defense Matrix)
5. 05-finops-0-dollar-architecture.svg        (Light Theme · Side-by-Side VS Cost Stack)
6. 06-devsecops-ci-cd-and-chaos.svg           (Dark Theme · Linear CI/CD + Chaos & SRE)

Usage:
    python scripts/generate_diagrams.py
    python scripts/generate_diagrams.py --verify
"""

from __future__ import annotations

import argparse
import html
import itertools
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Literal
from xml.parsers import expat

REPO_ROOT = Path(__file__).resolve().parent.parent
DIAGRAMS_DIR = REPO_ROOT / "docs" / "diagrams"

FONT_STACK = "Inter, 'Segoe UI', Roboto, -apple-system, BlinkMacSystemFont, sans-serif"
FORBIDDEN_TERMS = ("bytebytego", "byte go", "excalidraw", ":commit")

Side = Literal["top", "bottom", "left", "right"]
Lang = Literal["en", "es"]


def _hex_icon(inner: str, color: str = "#4285F4", accent: str = "#93C5FD") -> str:
    return (
        f'<polygon points="13,5 35,5 46,24 35,43 13,43 2,24" fill="{color}"/>'
        f'<polygon points="13,5 35,5 46,24 24,24 13,5" fill="{accent}" fill-opacity="0.25"/>'
        f'<g fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">{inner}</g>'
    )


def _round_icon(inner: str, color: str = "#334155") -> str:
    return (
        f'<rect x="3" y="3" width="42" height="42" rx="11" fill="{color}"/>'
        f'<g fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">{inner}</g>'
    )


ICONS: dict[str, str] = {
    "gcp_cloud_run": _hex_icon(
        '<path d="M16 14 L33 24 L16 34 Z" fill="#FFFFFF" stroke="none"/>'
        '<path d="M29 15 L36 24 L29 33" stroke="#FFFFFF" stroke-width="2.4"/>',
        "#3B82F6",
    ),
    "gcp_firestore": _hex_icon(
        '<polygon points="24,13 34,18 24,23 14,18" fill="#FFFFFF" stroke="none"/>'
        '<path d="M14 25 L24 30 L34 25 M14 31 L24 36 L34 31"/>',
        "#2563EB",
    ),
    "gcp_storage": _hex_icon(
        '<rect x="13" y="14" width="22" height="8" rx="2" fill="#FFFFFF" stroke="none"/>'
        '<rect x="13" y="25" width="22" height="9" rx="2"/>'
        '<circle cx="18" cy="29.5" r="1.5" fill="#FFFFFF" stroke="none"/>',
        "#0284C7",
    ),
    "gcp_iam": _hex_icon(
        '<circle cx="24" cy="18" r="5"/>'
        '<path d="M14 34 C14 28 34 28 34 34"/>'
        '<path d="M31 16 L36 16 M33.5 13.5 L33.5 18.5"/>',
        "#1D4ED8",
    ),
    "gcp_scheduler": _hex_icon(
        '<circle cx="24" cy="24" r="10"/><path d="M24 18 V24 L29 27"/>',
        "#0EA5E9",
    ),
    "gcp_vpc": _hex_icon(
        '<rect x="13" y="14" width="9" height="8" rx="1.5"/>'
        '<rect x="26" y="26" width="9" height="8" rx="1.5"/>'
        '<path d="M22 18 H30 V26"/>',
        "#EA580C",
    ),
    "gcp_translate": _hex_icon(
        '<path d="M14 18 H26 M20 14 V18 M16 18 C16 24 22 28 25 29 M24 18 C23 23 18 27 14 29"/>'
        '<path d="M26 34 L30 22 L34 34 M27.2 30 H32.8"/>',
        "#0284C7",
    ),
    "gcp_secrets": _hex_icon(
        '<rect x="15" y="22" width="18" height="12" rx="2.5"/>'
        '<path d="M19 22 V18 C19 14.5 29 14.5 29 18 V22"/>'
        '<circle cx="24" cy="28" r="1.8" fill="#FFFFFF" stroke="none"/>',
        "#6366F1",
    ),
    "gcp_monitoring": _hex_icon(
        '<path d="M13 31 L19 23 L25 27 L34 16"/>'
        '<circle cx="34" cy="16" r="2" fill="#FFFFFF" stroke="none"/>',
        "#0EA5E9",
    ),
    "cloudflare": _round_icon(
        '<path d="M14 30 H33 C36 30 37 25 33.5 24 C33 19 27 16 22 19 C18 18 14 21 14.5 25 '
        'C12 26 12 30 14 30 Z" fill="#FFFFFF" stroke="none"/>',
        "#F97316",
    ),
    "flutter": _round_icon(
        '<polygon points="26,11 14,23 18,27 34,11" fill="#FFFFFF" stroke="none"/>'
        '<polygon points="26,23 20,29 26,35 34,35 28,29 34,23" fill="#BAE6FD" stroke="none"/>',
        "#0284C7",
    ),
    "astro": _round_icon(
        '<path d="M24 12 L32 33 L27 31 L24 23 L21 31 L16 33 Z" fill="#FFFFFF" stroke="none"/>'
        '<path d="M21 35 C22 37 26 37 27 35" stroke="#FB923C" stroke-width="2.5"/>',
        "#6D28D9",
    ),
    "fastapi": _round_icon(
        '<circle cx="24" cy="24" r="11"/>'
        '<polygon points="25,15 19,25 24,25 23,33 29,23 24,23" fill="#FFFFFF" stroke="none"/>',
        "#0D9488",
    ),
    "users": _round_icon(
        '<circle cx="20" cy="19" r="4"/>'
        '<path d="M12 33 C12 27.5 28 27.5 28 33"/>'
        '<circle cx="31" cy="20" r="3"/>'
        '<path d="M29 32 C32 28.5 36 29.5 36 33"/>',
        "#0EA5E9",
    ),
    "admin_user": _round_icon(
        '<circle cx="24" cy="18" r="5"/>'
        '<path d="M14 34 C14 27.5 34 27.5 34 34"/>',
        "#6366F1",
    ),
    "mcp": _round_icon(
        '<circle cx="16" cy="24" r="4"/><circle cx="32" cy="16" r="4"/><circle cx="32" cy="32" r="4"/>'
        '<path d="M20 22.5 L28 17.5 M20 25.5 L28 30.5"/>',
        "#06B6D4",
    ),
    "ai_decision": _round_icon(
        '<circle cx="24" cy="24" r="10"/><path d="M19 24 L22.5 27.5 L29.5 20.5"/>',
        "#D97706",
    ),
    "ai_llm": _round_icon(
        '<path d="M24 12 L26.8 21.2 L36 24 L26.8 26.8 L24 36 L21.2 26.8 L12 24 L21.2 21.2 Z" '
        'fill="#FFFFFF" stroke="none"/>',
        "#7C3AED",
    ),
    "pdf_doc": _round_icon(
        '<path d="M16 12 H28 L34 18 V36 H16 Z"/>'
        '<path d="M28 12 V18 H34 M20 24 H30 M20 29 H27"/>',
        "#7C3AED",
    ),
    "shield_lock": _round_icon(
        '<path d="M24 12 L34 16 V24 C34 30 29.5 34.5 24 36.5 C18.5 34.5 14 30 14 24 V16 Z"/>'
        '<path d="M20 24 L23 27 L29 21"/>',
        "#E11D48",
    ),
    "shield_green": _round_icon(
        '<path d="M24 12 L34 16 V24 C34 30 29.5 34.5 24 36.5 C18.5 34.5 14 30 14 24 V16 Z"/>'
        '<path d="M20 24 L23 27 L29 21"/>',
        "#10B981",
    ),
    "passkey": _round_icon(
        '<circle cx="19" cy="22" r="5"/><path d="M23.5 24 H35 V28 M31 24 V27.5"/>',
        "#0D9488",
    ),
    "github": _round_icon(
        '<circle cx="18" cy="16" r="3"/><circle cx="18" cy="32" r="3"/><circle cx="31" cy="22" r="3"/>'
        '<path d="M18 19 V29 M18 28 C25 28 31 27 31 25"/>',
        "#334155",
    ),
    "grafana": _round_icon(
        '<rect x="13" y="25" width="4.5" height="9" rx="1" fill="#FFFFFF" stroke="none"/>'
        '<rect x="21.5" y="19" width="4.5" height="15" rx="1" fill="#FFFFFF" stroke="none"/>'
        '<rect x="30" y="14" width="4.5" height="20" rx="1" fill="#FFFFFF" stroke="none"/>',
        "#EA580C",
    ),
    "telegram": _round_icon(
        '<polygon points="35,14 12,23.5 20,26.5 31,18.5 23,28 30,34" fill="#FFFFFF" stroke="none"/>',
        "#0284C7",
    ),
    "chaos_bug": _round_icon(
        '<ellipse cx="24" cy="26" rx="6" ry="7.5"/>'
        '<path d="M20 18 L17 14 M28 18 L31 14 M15 24 H18 M30 24 H33 M15 30 H18 M30 30 H33"/>',
        "#E11D48",
    ),
    "catalog_grid": _round_icon(
        '<rect x="13" y="13" width="9" height="9" rx="2"/>'
        '<rect x="26" y="13" width="9" height="9" rx="2"/>'
        '<rect x="13" y="26" width="9" height="9" rx="2"/>'
        '<rect x="26" y="26" width="9" height="9" rx="2"/>',
        "#10B981",
    ),
    "code_block": _round_icon(
        '<path d="M19 18 L13 24 L19 30 M29 18 L35 24 L29 30 M26 16 L22 32"/>',
        "#4F46E5",
    ),
    "warning_flame": _round_icon(
        '<path d="M24 12 L35 33 H13 Z"/><path d="M24 20 V26"/><circle cx="24" cy="29.5" r="1.2" fill="#FFFFFF" stroke="none"/>',
        "#F59E0B",
    ),
    "rocket": _round_icon(
        '<path d="M24 11 C29 15 32 22 30 30 L24 35 L18 30 C16 22 19 15 24 11 Z"/>'
        '<circle cx="24" cy="21" r="2.5" fill="#FFFFFF" stroke="none"/>',
        "#10B981",
    ),
}


@dataclass(frozen=True)
class BoxRecord:
    group: str
    label: str
    x: float
    y: float
    w: float
    h: float


@dataclass(frozen=True)
class TextRecord:
    text: str
    x: float
    y: float
    max_w: float
    font_size: float
    anchor: str


@dataclass(frozen=True)
class SegmentRecord:
    x1: float
    y1: float
    x2: float
    y2: float


@dataclass
class SvgCanvas:
    slug: str
    width: int
    height: int
    bg: str
    theme: Literal["dark", "light"]
    defs: list[str] = field(default_factory=list)
    layers: list[str] = field(default_factory=list)
    boxes: list[BoxRecord] = field(default_factory=list)
    texts: list[TextRecord] = field(default_factory=list)
    segments: list[SegmentRecord] = field(default_factory=list)
    markers_added: dict[str, str] = field(default_factory=dict)

    def marker_id(self, color: str) -> str:
        clean = color.lstrip("#").lower()
        mid = f"arrow-{clean}"
        if mid not in self.markers_added:
            self.markers_added[mid] = (
                f'<marker id="{mid}" viewBox="0 0 10 10" refX="8.5" refY="5" '
                'markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
                f'<path d="M 1 1.5 L 9 5 L 1 8.5 z" fill="{color}"/>'
                "</marker>"
            )
        return mid

    def add_header(
        self,
        eyebrow: str,
        title_prefix: str,
        title_highlight: str,
        title_suffix: str,
        subtitle: str,
        accent: str,
        highlight_fill: str,
        highlight_text: str = "#FFFFFF",
    ) -> None:
        title_color = "#F8FAFC" if self.theme == "dark" else "#0F172A"
        sub_color = "#94A3B8" if self.theme == "dark" else "#475569"
        eyebrow_color = "#38BDF8" if self.theme == "dark" else accent

        # Left vertical accent pill
        self.layers.append(f'<rect x="48" y="34" width="6" height="72" rx="3" fill="{accent}"/>')
        self.add_text(eyebrow.upper(), 68, 50, max_w=900, font_size=12, weight=700, fill=eyebrow_color, letter_spacing=1.4)

        # Title with highlighted keyword pill
        tx = 68.0
        ty = 80.0
        if title_prefix:
            self.add_text(title_prefix, tx, ty, max_w=700, font_size=28, weight=800, fill=title_color)
            tx += len(title_prefix) * 15.8 + 10

        pill_w = max(120.0, len(title_highlight) * 15.8 + 26.0)
        self.layers.append(
            f'<rect x="{tx:.1f}" y="53" width="{pill_w:.1f}" height="36" rx="8" fill="{highlight_fill}"/>'
        )
        self.add_text(
            title_highlight,
            tx + pill_w / 2,
            78,
            max_w=pill_w - 16,
            font_size=24,
            weight=800,
            fill=highlight_text,
            anchor="middle",
        )
        tx += pill_w + 12
        if title_suffix:
            self.add_text(title_suffix, tx, ty, max_w=self.width - tx - 48, font_size=28, weight=800, fill=title_color)

        self.add_text(subtitle, 68, 106, max_w=self.width - 116, font_size=14, weight=500, fill=sub_color)

    def add_rect(
        self,
        x: float,
        y: float,
        w: float,
        h: float,
        *,
        rx: float = 14,
        fill: str = "#FFFFFF",
        stroke: str = "none",
        stroke_width: float = 1.5,
        dashed: bool = False,
        shadow: bool = False,
        group: str = "",
        label: str = "",
        fill_opacity: float = 1.0,
    ) -> None:
        attrs = [
            f'x="{x:.1f}"',
            f'y="{y:.1f}"',
            f'width="{w:.1f}"',
            f'height="{h:.1f}"',
            f'rx="{rx:.1f}"',
            f'fill="{fill}"',
        ]
        if fill_opacity < 1.0:
            attrs.append(f'fill-opacity="{fill_opacity:.2f}"')
        if stroke != "none":
            attrs.append(f'stroke="{stroke}"')
            attrs.append(f'stroke-width="{stroke_width:.1f}"')
        if dashed:
            attrs.append('stroke-dasharray="7 5"')
        if shadow:
            attrs.append('filter="url(#card-shadow)"')
        self.layers.append(f"<rect {' '.join(attrs)}/>")
        if group:
            self.boxes.append(BoxRecord(group=group, label=label or group, x=x, y=y, w=w, h=h))

    def add_text(
        self,
        text: str,
        x: float,
        y: float,
        *,
        max_w: float,
        font_size: float = 14,
        weight: int = 500,
        fill: str = "#0F172A",
        anchor: str = "start",
        letter_spacing: float = 0.0,
        track: bool = True,
    ) -> None:
        extra = f' letter-spacing="{letter_spacing}"' if letter_spacing else ""
        self.layers.append(
            f'<text x="{x:.1f}" y="{y:.1f}" text-anchor="{anchor}" '
            f'font-family="{FONT_STACK}" font-size="{font_size}" font-weight="{weight}" '
            f'fill="{fill}"{extra}>{html.escape(text)}</text>'
        )
        if track:
            self.texts.append(TextRecord(text=text, x=x, y=y, max_w=max_w, font_size=font_size, anchor=anchor))

    def add_icon(self, icon_key: str, x: float, y: float, size: float = 40.0) -> None:
        scale = size / 48.0
        self.layers.append(f'<g transform="translate({x:.1f},{y:.1f}) scale({scale:.4f})">{ICONS[icon_key]}</g>')

    def add_pill(
        self,
        text: str,
        cx: float,
        cy: float,
        *,
        fill: str,
        text_color: str = "#FFFFFF",
        stroke: str = "none",
        font_size: float = 12,
        height: float = 26,
        min_w: float = 76,
    ) -> float:
        w = max(min_w, len(text) * font_size * 0.62 + 22)
        x = cx - w / 2
        y = cy - height / 2
        stroke_attr = f' stroke="{stroke}" stroke-width="1.2"' if stroke != "none" else ""
        self.layers.append(
            f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{height:.1f}" '
            f'rx="{height / 2:.1f}" fill="{fill}"{stroke_attr}/>'
        )
        self.add_text(
            text,
            cx,
            cy + font_size * 0.35,
            max_w=w - 12,
            font_size=font_size,
            weight=700,
            fill=text_color,
            anchor="middle",
        )
        return w

    def add_step_circle(self, num: int | str, cx: float, cy: float, fill: str, r: float = 13.0) -> None:
        self.layers.append(
            f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="{r:.1f}" fill="{fill}" stroke="{self.bg}" stroke-width="2.5"/>'
        )
        self.add_text(
            str(num),
            cx,
            cy + 4.5,
            max_w=r * 1.8,
            font_size=12,
            weight=800,
            fill="#FFFFFF",
            anchor="middle",
            track=False,
        )

    def add_arrow(
        self,
        points: list[tuple[float, float]],
        *,
        color: str = "#64748B",
        width: float = 2.2,
        dashed: bool = False,
        end_arrow: bool = True,
    ) -> None:
        pts_str = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
        attrs = [
            f'points="{pts_str}"',
            'fill="none"',
            f'stroke="{color}"',
            f'stroke-width="{width:.1f}"',
            'stroke-linecap="round"',
            'stroke-linejoin="round"',
        ]
        if dashed:
            attrs.append('stroke-dasharray="6 5"')
        if end_arrow:
            attrs.append(f'marker-end="url(#{self.marker_id(color)})"')
        self.layers.append(f"<polyline {' '.join(attrs)}/>")
        for (x1, y1), (x2, y2) in itertools.pairwise(points):
            self.segments.append(SegmentRecord(x1=x1, y1=y1, x2=x2, y2=y2))

    def to_svg(self) -> str:
        shadow_filter = (
            '<filter id="card-shadow" x="-6%" y="-6%" width="112%" height="116%">'
            '<feDropShadow dx="0" dy="4" stdDeviation="6" flood-color="#020617" '
            f'flood-opacity="{"0.35" if self.theme == "dark" else "0.08"}"/>'
            "</filter>"
        )
        defs_all = [shadow_filter, *self.defs, *self.markers_added.values()]
        grid_dots = ""
        if self.theme == "dark":
            grid_dots = (
                '<pattern id="dot-grid" width="28" height="28" patternUnits="userSpaceOnUse">'
                '<circle cx="14" cy="14" r="1" fill="#1E293B"/>'
                "</pattern>"
                f'<rect width="{self.width}" height="{self.height}" fill="url(#dot-grid)"/>'
            )
        else:
            grid_dots = (
                '<pattern id="dot-grid" width="28" height="28" patternUnits="userSpaceOnUse">'
                '<circle cx="14" cy="14" r="1" fill="#E2E8F0"/>'
                "</pattern>"
                f'<rect width="{self.width}" height="{self.height}" fill="url(#dot-grid)" opacity="0.65"/>'
            )

        body = "\n  ".join(self.layers)
        defs_xml = "\n    ".join(defs_all)
        return (
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {self.width} {self.height}" '
            f'width="{self.width}" height="{self.height}" role="img" aria-label="{html.escape(self.slug)}">\n'
            f"  <defs>\n    {defs_xml}\n  </defs>\n"
            f'  <rect width="{self.width}" height="{self.height}" fill="{self.bg}"/>\n'
            f"  {grid_dots}\n"
            f"  {body}\n"
            "</svg>\n"
        )


# ---------------------------------------------------------------------------
# Diagram 01 — Dark Theme · 4-Tier Top-Down Layered Cloud Architecture
# ---------------------------------------------------------------------------
def render_01_system_overview(lang: Lang = "en") -> SvgCanvas:
    es = lang == "es"
    c = SvgCanvas("01-system-overview-cloud", 1440, 880, "#0B1120", "dark")
    c.add_header(
        eyebrow="01 · Arquitectura Cloud Global" if es else "01 · System Architecture Overview",
        title_prefix="Topología Multi-Cloud" if es else "Multi-Cloud",
        title_highlight="$0/mes" if es else "$0/mo",
        title_suffix="Serverless" if es else "Serverless Topology",
        subtitle=(
            "Cloudflare Edge delante de Cloud Run v2 scale-to-zero, límites IAM privados y Firestore + GCS."
            if es
            else "Cloudflare Edge in front of scale-to-zero Cloud Run v2, private IAM boundaries, and Firestore + GCS."
        ),
        accent="#38BDF8",
        highlight_fill="#0EA5E9",
    )

    # Tier 1: Entry & Actors (y=144..216)
    c.add_text(
        "1 · CLIENTES Y CANALES DE ENTRADA" if es else "1 · CLIENTS & ENTRY CHANNELS",
        52,
        134,
        max_w=460,
        font_size=11,
        weight=700,
        fill="#64748B",
        letter_spacing=1.2,
    )
    actors = [
        ("Demo Pública" if es else "Public Demo", "builder.flm33p.com (Sandbox)", "warning_flame", 48, 300, "#F59E0B"),
        ("Visitantes" if es else "Public Visitors", "*.flm33p.com (Multisitio)" if es else "*.flm33p.com (Multi-Site)", "users", 376, 306, "#38BDF8"),
        ("Estudio Admin" if es else "Admin Studio", "studio.flm33p.com (OIDC)", "admin_user", 708, 304, "#818CF8"),
        ("IDE IA / Agentes" if es else "AI IDE / Agents", "Cliente MCP" if es else "MCP Protocol Client", "mcp", 1044, 348, "#22D3EE"),
    ]
    for title, sub, icon, x, w, border in actors:
        c.add_rect(x, 144, w, 72, rx=14, fill="#1E293B", stroke=border, stroke_width=1.4, shadow=True, group="tier1", label=title)
        c.add_icon(icon, x + 16, 159, 42)
        c.add_text(title, x + 70, 174, max_w=w - 84, font_size=15, weight=700, fill="#F8FAFC")
        c.add_text(sub, x + 70, 196, max_w=w - 84, font_size=12, weight=500, fill="#94A3B8")

    # Tier 2: Global Edge & Identity Routing (y=268..350)
    c.add_text(
        "2 · ENRUTAMIENTO EDGE Y ACCESO ZERO-BEARER" if es else "2 · EDGE ROUTING & ZERO-BEARER ENTRY",
        52,
        256,
        max_w=540,
        font_size=11,
        weight=700,
        fill="#64748B",
        letter_spacing=1.2,
    )
    c.add_rect(48, 268, 964, 82, rx=16, fill="#162033", stroke="#F97316", stroke_width=1.6, shadow=True, group="tier2", label="Cloudflare Edge")
    c.add_icon("cloudflare", 68, 287, 44)
    c.add_text(
        "Cloudflare Edge y Worker Load Balancer" if es else "Cloudflare Edge & Worker Load Balancer",
        126,
        299,
        max_w=480,
        font_size=16,
        weight=700,
        fill="#FFF7ED",
    )
    c.add_text(
        "WAF · TLS · Caché ES/EN · Respaldo Stale 24h · Firma de Origen"
        if es
        else "WAF · TLS · ES/EN Edge Cache · 24h Stale Failover · Origin Verification",
        126,
        323,
        max_w=650,
        font_size=13,
        weight=500,
        fill="#CBD5E1",
    )
    c.add_pill("100k Req/Día Gratis" if es else "100k Free Req/Day", 918, 309, fill="#EA580C", font_size=11.5)

    c.add_rect(1044, 268, 348, 82, rx=16, fill="#162033", stroke="#22D3EE", stroke_width=1.6, shadow=True, group="tier2", label="IAM OIDC Bridge")
    c.add_icon("gcp_iam", 1064, 287, 44)
    c.add_text("Puente Cloud Run IAM" if es else "Cloud Run IAM Bridge", 1122, 299, max_w=254, font_size=15, weight=700, fill="#ECFEFF")
    c.add_text("OIDC Keyless · Solo MCP" if es else "Keyless OIDC · Scoped to MCP", 1122, 323, max_w=254, font_size=12.5, weight=500, fill="#94A3B8")

    for cx, col in [(198, "#F59E0B"), (529, "#38BDF8"), (860, "#818CF8"), (1218, "#22D3EE")]:
        c.add_arrow([(cx, 216), (cx, 268)], color=col, width=2.2)
    c.add_step_circle(1, 360, 268, "#F97316")

    # Tier 3: Serverless Compute (y=412..610)
    c.add_text(
        "3 · CÓMPUTO SERVERLESS (CLOUD RUN v2 · ESCALADO A CERO)" if es else "3 · SERVERLESS COMPUTE (CLOUD RUN v2 · MIN INSTANCES = 0)",
        52,
        400,
        max_w=700,
        font_size=11,
        weight=700,
        fill="#64748B",
        letter_spacing=1.2,
    )
    c.add_rect(48, 412, 300, 198, rx=18, fill="#1C1414", stroke="#F59E0B", stroke_width=1.6, dashed=True)
    c.add_text("Sandbox Demo Aislado" if es else "Isolated Demo Sandbox", 70, 438, max_w=260, font_size=13, weight=700, fill="#FCD34D")
    c.add_rect(66, 456, 264, 134, rx=14, fill="#291D1A", stroke="#FB923C", stroke_width=1.3, shadow=True, group="tier3", label="Demo Sandbox")
    c.add_icon("gcp_vpc", 82, 474, 38)
    c.add_text("Panel Demo (builder.)" if es else "Demo Panel (builder.)", 130, 492, max_w=190, font_size=14.5, weight=700, fill="#FFF7ED")
    c.add_text("0 Roles · VPC Deny-All" if es else "0 Roles · Deny-All VPC", 130, 513, max_w=190, font_size=12, weight=500, fill="#FDBA74")
    c.add_pill("Impacto Cero" if es else "Zero Blast Radius", 198, 558, fill="#DC2626", font_size=11.5)

    c.add_rect(376, 412, 1016, 198, rx=18, fill="#111C31", stroke="#334155", stroke_width=1.5)
    c.add_text(
        "Servicios Cloud Run de Producción (Malla IAM Privada)" if es else "Production Cloud Run Services (Private IAM Mesh)",
        398,
        438,
        max_w=540,
        font_size=13,
        weight=700,
        fill="#CBD5E1",
    )

    c.add_rect(396, 456, 272, 134, rx=14, fill="#1E293B", stroke="#10B981", stroke_width=1.5, shadow=True, group="tier3", label="Web Engine")
    c.add_icon("astro", 414, 474, 40)
    c.add_text("Motor Web (SSR)" if es else "Web Engine (SSR)", 466, 492, max_w=190, font_size=15, weight=700, fill="#ECFDF5")
    c.add_text("Astro + React + Tailwind", 466, 513, max_w=190, font_size=12, weight=500, fill="#94A3B8")
    c.add_pill("Plano Público" if es else "Public Data Plane", 532, 558, fill="#059669", font_size=11.5)

    c.add_rect(714, 456, 280, 134, rx=14, fill="#1E293B", stroke="#818CF8", stroke_width=1.5, shadow=True, group="tier3", label="Admin Studio")
    c.add_icon("flutter", 732, 474, 40)
    c.add_text("Estudio Admin + Proxy" if es else "Admin Studio + Proxy", 784, 492, max_w=198, font_size=15, weight=700, fill="#EEF2FF")
    c.add_text("Flutter Web + Node OIDC", 784, 513, max_w=198, font_size=12, weight=500, fill="#94A3B8")
    c.add_pill("Plano de Control" if es else "Admin Control Plane", 854, 558, fill="#4F46E5", font_size=11.5)

    c.add_rect(1066, 456, 304, 134, rx=14, fill="#1E293B", stroke="#38BDF8", stroke_width=1.6, shadow=True, group="tier3", label="Backend API")
    c.add_icon("fastapi", 1084, 474, 40)
    c.add_text("FastAPI + FastMCP", 1136, 492, max_w=220, font_size=15, weight=700, fill="#F0F9FF")
    c.add_text("Core REST + Servidor MCP" if es else "REST Core + MCP Server", 1136, 513, max_w=220, font_size=12, weight=500, fill="#94A3B8")
    c.add_pill("Solo IAM Privado" if es else "Private IAM Only", 1218, 558, fill="#0284C7", font_size=11.5)

    c.add_arrow([(198, 350), (198, 456)], color="#F59E0B", width=2.0, dashed=True)
    c.add_arrow([(532, 350), (532, 456)], color="#10B981", width=2.2)
    c.add_step_circle(2, 532, 384, "#10B981")

    c.add_arrow([(854, 350), (854, 456)], color="#818CF8", width=2.2)
    c.add_step_circle(3, 854, 384, "#6366F1")

    c.add_arrow([(1218, 350), (1218, 456)], color="#22D3EE", width=2.2, dashed=True)
    c.add_step_circle(4, 1218, 384, "#0891B2")

    c.add_arrow([(532, 590), (532, 626), (1168, 626), (1168, 590)], color="#10B981", width=2.2)
    c.add_arrow([(994, 523), (1066, 523)], color="#818CF8", width=2.4)

    # Tier 4: Data, AI & SRE Foundation (y=682..828)
    c.add_text(
        "4 · PERSISTENCIA, MOTORES IA Y OBSERVABILIDAD" if es else "4 · PERSISTENCE, AI ENGINES & OBSERVABILITY",
        52,
        668,
        max_w=600,
        font_size=11,
        weight=700,
        fill="#64748B",
        letter_spacing=1.2,
    )
    tier4 = [
        ("Firestore Native", "Sitios, Vectores y Analítica" if es else "Sites, Vectors & Analytics", "Gratis 1 GiB + 50k Lect." if es else "Free 1 GiB + 50k Reads", "gcp_firestore", 48, "#3B82F6"),
        ("Cloud Storage", "Medios Privados y Backups" if es else "Private Media & Backups", "URLs Firmadas · Solo IAM" if es else "Signed GET · IAM Only", "gcp_storage", 388, "#0EA5E9"),
        ("Motores IA" if es else "AI Inference Engines", "Gemini · Clef · Ollama", "System 1 + Pool System 2" if es else "System 1 + System 2 Pool", "ai_llm", 728, "#8B5CF6"),
        ("Ops y SRE" if es else "Ops & SRE Stack", "Scheduler · Grafana · Telegram", "Sync 6h y Alertas Coste" if es else "6h Sync & Budget Alerts", "grafana", 1068, "#EC4899"),
    ]
    for title, sub, badge, icon, x, accent in tier4:
        c.add_rect(x, 682, 324, 146, rx=16, fill="#162033", stroke=accent, stroke_width=1.5, shadow=True, group="tier4", label=title)
        c.add_icon(icon, x + 20, 702, 42)
        c.add_text(title, x + 76, 720, max_w=230, font_size=15.5, weight=700, fill="#F8FAFC")
        c.add_text(sub, x + 76, 742, max_w=230, font_size=12.5, weight=500, fill="#94A3B8")
        c.add_pill(badge, x + 162, 792, fill="#1E293B", text_color="#E2E8F0", stroke=accent, font_size=11.5)

    c.add_arrow([(1230, 590), (1230, 648), (210, 648), (210, 682)], color="#38BDF8", width=2.2)
    c.add_arrow([(1230, 648), (550, 648), (550, 682)], color="#38BDF8", width=2.2)
    c.add_arrow([(1230, 648), (890, 648), (890, 682)], color="#38BDF8", width=2.2)
    c.add_arrow([(1230, 648), (1230, 682)], color="#38BDF8", width=2.2)
    c.add_step_circle(5, 1230, 648, "#0284C7")

    return c


# ---------------------------------------------------------------------------
# Diagram 02 — Light Editorial Theme · Split "Two Worlds" Isolation Blueprint
# ---------------------------------------------------------------------------
def render_02_dual_inference(lang: Lang = "en") -> SvgCanvas:
    es = lang == "es"
    c = SvgCanvas("02-control-vs-data-plane-inference", 1440, 880, "#F8FAFC", "light")
    c.add_header(
        eyebrow="02 · Inferencia Dual y Aislamiento de Planos" if es else "02 · Dual Inference & Isolation Architecture",
        title_prefix="Plano de Control" if es else "Control Plane",
        title_highlight="vs Plano de Datos" if es else "vs Data Plane",
        title_suffix="IA" if es else "Inference",
        subtitle=(
            "Separación estricta entre creación administrativa y visitas públicas con 4 motores especializados."
            if es
            else "Strict separation between admin build pipelines and visitor runtime paths using 4 specialized engines."
        ),
        accent="#4F46E5",
        highlight_fill="#10B981",
    )

    c.add_rect(48, 138, 540, 578, rx=18, fill="#EEF2FF", stroke="#818CF8", stroke_width=1.6, shadow=True)
    c.add_text(
        "PLANO DE CONTROL · ADMIN Y CREACIÓN" if es else "CONTROL PLANE · ADMIN & BUILD TIME",
        74,
        170,
        max_w=480,
        font_size=13,
        weight=800,
        fill="#3730A3",
        letter_spacing=1.0,
    )
    c.add_text(
        "Solo propietarios autenticados · Inaccesible para visitantes"
        if es
        else "Authenticated owners only · Can never be triggered by public visitors",
        74,
        191,
        max_w=488,
        font_size=12.5,
        weight=500,
        fill="#4338CA",
    )

    ctrl_cards = [
        (
            "Estudio Admin y MCP Acotado" if es else "Admin Studio & Scoped MCP",
            "Login Google OIDC · Gestiona planes y catálogos" if es else "Google OIDC login · Manage blueprints & catalogs",
            "admin_user",
            214,
            "#4F46E5",
        ),
        (
            "Bóveda Cifrada de Secretos" if es else "Encrypted Secret Vault",
            "Claves API admin cifradas con AES-256-GCM" if es else "Admin API keys stored with AES-256-GCM",
            "gcp_secrets",
            338,
            "#4F46E5",
        ),
        (
            "Creación Agéntica y Sync 6h" if es else "Agentic Creation & 6h Sync",
            "Genera diseño, traducciones y bloques vectoriales" if es else "Generates layouts, translations & vector chunks",
            "code_block",
            462,
            "#4F46E5",
        ),
        (
            "Especificación Web Publicada" if es else "Published Site Specification",
            "Instantánea validada de solo lectura para público" if es else "Validated read-only snapshot served to public",
            "gcp_firestore",
            586,
            "#059669",
        ),
    ]
    for idx, (title, sub, icon, y, stroke) in enumerate(ctrl_cards, start=1):
        c.add_rect(76, y, 484, 92, rx=14, fill="#FFFFFF", stroke=stroke, stroke_width=1.5, shadow=True, group="ctrl", label=title)
        c.add_icon(icon, 96, y + 24, 44)
        c.add_text(title, 154, y + 40, max_w=386, font_size=15.5, weight=700, fill="#0F172A")
        c.add_text(sub, 154, y + 63, max_w=386, font_size=12.5, weight=500, fill="#475569")
        if idx < len(ctrl_cards):
            c.add_arrow([(318, y + 92), (318, y + 124)], color="#6366F1", width=2.2)

    c.add_arrow([(668, 156), (668, 586)], color="#E11D48", width=2.8, dashed=True, end_arrow=False)
    c.add_arrow([(668, 658), (668, 704)], color="#E11D48", width=2.8, dashed=True, end_arrow=False)
    c.add_rect(606, 260, 124, 96, rx=14, fill="#FFF1F2", stroke="#E11D48", stroke_width=1.8, shadow=True, group="wall", label="Isolation Wall")
    c.add_icon("shield_lock", 648, 272, 40)
    c.add_text("AISLAMIENTO" if es else "ISOLATION", 668, 330, max_w=110, font_size=11.5, weight=800, fill="#9F1239", anchor="middle")
    c.add_text("Claves y Cuotas" if es else "Keys & Quotas", 668, 346, max_w=110, font_size=11, weight=600, fill="#BE123C", anchor="middle")

    c.add_arrow([(560, 632), (742, 632)], color="#059669", width=2.8)
    c.add_pill("Spec Solo Lectura" if es else "Read-Only Spec", 668, 606, fill="#059669", font_size=11, height=24, min_w=108)

    c.add_rect(742, 138, 650, 578, rx=18, fill="#ECFDF5", stroke="#10B981", stroke_width=1.6, shadow=True)
    c.add_text(
        "PLANO DE DATOS · VISITANTES EN RUNTIME" if es else "DATA PLANE · PUBLIC VISITORS AT RUNTIME",
        768,
        170,
        max_w=590,
        font_size=13,
        weight=800,
        fill="#065F46",
        letter_spacing=1.0,
    )
    c.add_text(
        "4 motores por tipo de carga · Enrutado rápido con cuotas aisladas"
        if es
        else "4 workload-matched engines · High-speed routing with strict budget isolation",
        768,
        191,
        max_w=596,
        font_size=12.5,
        weight=500,
        fill="#047857",
    )

    lanes = [
        (
            "Consultas de Catálogo" if es else "Catalog & Portfolio Queries",
            "Filtros y búsqueda directa en Firestore" if es else "Direct Firestore filtering & search for items",
            "0 TOKENS",
            "#059669",
            "catalog_grid",
            214,
        ),
        (
            "Decisión Rápida System 1" if es else "System 1 Fast Decision",
            "Rúbricas y routing en Gemini / Clef / Ollama" if es else "Rubrics & routing via Gemini / Clef / Ollama",
            "~100ms · 0 TOK SALIDA" if es else "~100ms · 0 OUT TOKENS",
            "#D97706",
            "ai_decision",
            338,
        ),
        (
            "RAG Multi-Modelo System 2" if es else "System 2 Multi-Model RAG",
            "Pool de 3 modelos con failover y caché compartida" if es else "3-model pool with failover & response cache",
            "POOL 3 MODELOS" if es else "3-MODEL POOL",
            "#0284C7",
            "ai_llm",
            462,
        ),
        (
            "PDF LaTeX en Navegador" if es else "Client-Side LaTeX PDF",
            "Compila CVs moderncv directo en el navegador" if es else "Compiles moderncv CVs in visitor browser",
            "$0 COSTE SERVIDOR" if es else "$0 SERVER COST",
            "#7C3AED",
            "pdf_doc",
            586,
        ),
    ]
    for title, sub, badge, accent, icon, y in lanes:
        c.add_rect(768, y, 598, 98, rx=14, fill="#FFFFFF", stroke=accent, stroke_width=1.5, shadow=True, group="data", label=title)
        c.add_rect(768, y, 8, 98, rx=4, fill=accent)
        c.add_icon(icon, 792, y + 27, 44)
        c.add_text(title, 850, y + 41, max_w=330, font_size=15.5, weight=700, fill="#0F172A")
        c.add_text(sub, 850, y + 64, max_w=336, font_size=12, weight=500, fill="#475569")
        c.add_pill(badge, 1272, y + 49, fill=accent, font_size=11, height=28, min_w=138)

    c.add_rect(48, 748, 1344, 92, rx=16, fill="#0F172A", stroke="#334155", stroke_width=1.4, shadow=True)
    c.add_text(
        "CAPA ACTIVA DE PROTECCIÓN EN RUNTIME" if es else "ACTIVE RUNTIME PROTECTION LAYER",
        76,
        777,
        max_w=360,
        font_size=12,
        weight=800,
        fill="#38BDF8",
        letter_spacing=1.1,
    )
    c.add_text(
        "Toda petición pública pasa escudos System 1 y deterministas" if es else "Every visitor request passes System 1 & deterministic shields",
        76,
        801,
        max_w=430,
        font_size=12,
        weight=500,
        fill="#94A3B8",
    )
    shields = [
        ("Guardarraíl Alcance" if es else "Scope Guardrail", 610, "#E11D48"),
        ("Saneador HTML Rust" if es else "Rust HTML Sanitizer", 812, "#0284C7"),
        ("Fetcher Anti-SSRF" if es else "Anti-SSRF Fetcher", 1018, "#D97706"),
        ("Rate Limit por IP" if es else "Per-IP Rate Limiting", 1228, "#10B981"),
    ]
    for label, cx, col in shields:
        c.add_pill(label, cx, 794, fill="#1E293B", text_color="#F8FAFC", stroke=col, font_size=12, height=34, min_w=176)

    return c


# ---------------------------------------------------------------------------
# Diagram 03 — Light Editorial Theme · 4 Horizontal Swimlanes
# ---------------------------------------------------------------------------
def render_03_agentic_harness(lang: Lang = "en") -> SvgCanvas:
    es = lang == "es"
    c = SvgCanvas("03-agentic-harness-v4-pipeline", 1440, 880, "#FFFFFF", "light")
    c.add_header(
        eyebrow="03 · Pipeline de Creación Agéntica" if es else "03 · Agentic Creation Pipeline",
        title_prefix="Cómo el" if es else "How the",
        title_highlight="Harness Agéntico" if es else "Agentic Harness",
        title_suffix="Construye Webs" if es else "Builds Sites",
        subtitle=(
            "Cuatro carriles secuenciales desde ingesta de fuentes hasta validación WCAG AA, reparación y publicación."
            if es
            else "Four sequential swimlanes from source ingestion to WCAG AA verification, bounded repair, and live publishing."
        ),
        accent="#6366F1",
        highlight_fill="#4F46E5",
    )

    swimlanes = [
        (
            "FASE 01" if es else "PHASE 01",
            "Contexto y Plan" if es else "Context & Plan",
            "#EEF2FF",
            "#4F46E5",
            "#C7D2FE",
            [
                ("Guardar Borrador" if es else "Save Draft State", "Persiste configuración segura" if es else "Persist configuration safely", "gcp_firestore"),
                ("Ingestar Contexto" if es else "Ingest Context", "Repos GitHub, PDFs y URLs" if es else "GitHub repos, PDFs & URLs", "github"),
                ("Planificar Blueprint" if es else "Plan Site Blueprint", "Define layout, tokens y slots" if es else "Define layout, tokens & slots", "ai_llm"),
            ],
        ),
        (
            "FASE 02" if es else "PHASE 02",
            "Diseño e Idiomas" if es else "Build & Localize",
            "#F0F9FF",
            "#0284C7",
            "#BAE6FD",
            [
                ("Cargar Skills UI" if es else "Load UI Skills", "Contexto acotado por tarea" if es else "Focused context per domain", "code_block"),
                ("Generar Página" if es else "Generate Full Page", "Layout y secciones en 1 pasada" if es else "Single-pass layout & sections", "astro"),
                ("Traducir ES / EN" if es else "Translate ES / EN", "Cloud Translation Capa Gratis" if es else "Cloud Translation Free Tier", "gcp_translate"),
            ],
        ),
        (
            "FASE 03" if es else "PHASE 03",
            "Catálogo y RAG" if es else "Enrich & Index",
            "#FFFBEB",
            "#D97706",
            "#FDE68A",
            [
                ("Enriquecer Catálogos" if es else "Enrich Catalogs", "Lote de fichas y medios" if es else "Batch media & card items", "catalog_grid"),
                ("Crear Rúbricas IA" if es else "Build Scoring Rubrics", "Configura evaluadores System 1" if es else "Configure System 1 evaluators", "ai_decision"),
                ("Indexar Base RAG" if es else "Index Knowledge Base", "Prepara vectores por sección" if es else "Prepare embeddings for RAG", "gcp_firestore"),
            ],
        ),
        (
            "FASE 04" if es else "PHASE 04",
            "Validar y Lanzar" if es else "Verify & Publish",
            "#ECFDF5",
            "#059669",
            "#A7F3D0",
            [
                ("Auditoría 0-Tokens" if es else "0-Token Audit", "Sanea HTML y contraste AA" if es else "Sanitize HTML & check WCAG AA", "shield_green"),
                ("Reparación Acotada" if es else "Bounded Repair", "Máx. 1 reintento si hay fallo" if es else "Max 1 targeted retry on error", "warning_flame"),
                ("Publicar Web Viva" if es else "Publish Live Site", "Actualiza spec y borde" if es else "Update public spec & edge", "rocket"),
            ],
        ),
    ]

    lane_y = 142
    lane_h = 134
    lane_gap = 18

    for idx, (phase, pname, bg, accent, border, steps) in enumerate(swimlanes):
        c.add_rect(48, lane_y, 1344, lane_h, rx=16, fill=bg, stroke=border, stroke_width=1.4)
        c.add_rect(64, lane_y + 18, 178, lane_h - 36, rx=12, fill=accent, shadow=True)
        c.add_text(phase, 153, lane_y + 52, max_w=150, font_size=12, weight=800, fill="#E2E8F0", anchor="middle", letter_spacing=1.2)
        c.add_text(pname, 153, lane_y + 80, max_w=156, font_size=16, weight=800, fill="#FFFFFF", anchor="middle")

        card_w = 340
        card_gap = 48
        start_x = 274
        for s_idx, (stitle, ssub, sicon) in enumerate(steps):
            cx = start_x + s_idx * (card_w + card_gap)
            cy = lane_y + 20
            ch = lane_h - 40
            c.add_rect(cx, cy, card_w, ch, rx=12, fill="#FFFFFF", stroke=border, stroke_width=1.4, shadow=True, group=f"lane{idx}", label=stitle)
            c.add_icon(sicon, cx + 16, cy + 25, 42)
            c.add_text(stitle, cx + 70, cy + 41, max_w=252, font_size=15, weight=700, fill="#0F172A")
            c.add_text(ssub, cx + 70, cy + 63, max_w=252, font_size=12.5, weight=500, fill="#475569")
            if s_idx < 2:
                ax1 = cx + card_w + 4
                ax2 = cx + card_w + card_gap - 4
                ay = cy + ch / 2
                c.add_arrow([(ax1, ay), (ax2, ay)], color=accent, width=2.4)

        if idx < len(swimlanes) - 1:
            c.add_arrow([(153, lane_y + lane_h - 16), (153, lane_y + lane_h + lane_gap + 16)], color="#64748B", width=2.4)

        lane_y += lane_h + lane_gap

    c.add_rect(48, 756, 1344, 90, rx=16, fill="#0F172A", stroke="#334155", stroke_width=1.4, shadow=True)
    c.add_text(
        "CICLO POST-PUBLICACIÓN Y RESILIENCIA" if es else "POST-PUBLISH & RESILIENCE",
        76,
        785,
        max_w=320,
        font_size=12,
        weight=800,
        fill="#38BDF8",
        letter_spacing=1.1,
    )
    c.add_text(
        "Iteración segura tras lanzar sin romper el sitio en vivo" if es else "Safe iteration after launch without breaking the live website",
        76,
        809,
        max_w=440,
        font_size=12.5,
        weight=500,
        fill="#94A3B8",
    )
    chips = [
        ("Stream SSE en Vivo" if es else "Live SSE Streaming", 624, "#4F46E5"),
        ("Parcheo Incremental" if es else "Incremental Patching", 818, "#0284C7"),
        ("Ajustes a 0 Tokens" if es else "0-Token Config Edits", 1018, "#D97706"),
        ("Rollback 10 Versiones" if es else "10-Version Rollback", 1222, "#10B981"),
    ]
    for label, cx, col in chips:
        c.add_pill(label, cx, 801, fill="#1E293B", text_color="#F8FAFC", stroke=col, font_size=12, height=34, min_w=172)

    return c


# ---------------------------------------------------------------------------
# Diagram 04 — Dark Theme · 4-Layer Defense Matrix
# ---------------------------------------------------------------------------
def render_04_security_zero_bearer(lang: Lang = "en") -> SvgCanvas:
    es = lang == "es"
    c = SvgCanvas("04-zero-bearer-security-threat-model", 1440, 880, "#0B1120", "dark")
    c.add_header(
        eyebrow="04 · Seguridad y Modelo de Amenazas" if es else "04 · Security & Threat Model",
        title_prefix="Matriz de" if es else "Zero-Bearer",
        title_highlight="Defensa Zero-Bearer" if es else "Defense Matrix",
        title_suffix="y Aislamiento" if es else "& Isolation",
        subtitle=(
            "Cada vector de ataque queda neutralizado mediante controles hardware, IAM, criptografía y red."
            if es
            else "Every threat vector is neutralized by dedicated hardware-backed, IAM, cryptographic, or network controls."
        ),
        accent="#E11D48",
        highlight_fill="#E11D48",
    )

    cols = [
        (48, 360, "VECTOR DE ATAQUE / AMENAZA" if es else "ATTACK VECTOR / THREAT", "#FB7185", "#2A121B", "#881337"),
        (456, 510, "CONTROL DE SEGURIDAD ACTIVO" if es else "ACTIVE SECURITY CONTROL", "#38BDF8", "#0F223A", "#0369A1"),
        (1014, 378, "GARANTÍA VERIFICADA" if es else "VERIFIED GUARANTEE", "#34D399", "#0D2622", "#047857"),
    ]
    for x, w, title, text_col, bg_col, border in cols:
        c.add_rect(x, 138, w, 38, rx=10, fill=bg_col, stroke=border, stroke_width=1.2)
        c.add_text(title, x + w / 2, 162, max_w=w - 20, font_size=12, weight=800, fill=text_col, anchor="middle", letter_spacing=1.1)

    rows = [
        (
            "1 · Perímetro y Admin" if es else "1 · Perimeter & Admin",
            "Bots, Fuerza Bruta y Secuestro" if es else "Bots, Brute Force & Session Hijack",
            "Endpoints expuestos y tokens robados" if es else "Exposed admin endpoints & stolen tokens",
            "WAF + OIDC + Passkeys WebAuthn" if es else "WAF + OIDC + WebAuthn Passkeys",
            "Llaves hardware en studio. + cookies HttpOnly" if es else "Hardware-bound keys on studio. + HttpOnly cookies",
            "Admin con Llave Hardware" if es else "Hardware-Locked Admin",
            "Login Passkey en studio. · 0 claves" if es else "Passkey login on studio. · 0 passwords",
            "passkey",
            "#06B6D4",
        ),
        (
            "2 · Identidad Cloud" if es else "2 · Cloud Identity",
            "Claves Filtradas y Movimiento" if es else "Leaked Keys & Lateral Movement",
            "Tokens estáticos o cuentas con exceso" if es else "Static bearer tokens or over-privileged SAs",
            "IAM Zero-Bearer + 8 SAs Acotadas" if es else "Zero-Bearer IAM + 8 Scoped SAs",
            "Backend privado sin allUsers; MCP aislado" if es else "Private backend denies allUsers; MCP cannot hit REST",
            "Cero Claves JSON" if es else "Zero Static JSON Keys",
            "Tokens OIDC efímeros por servicio" if es else "Short-lived OIDC identity per service",
            "gcp_iam",
            "#818CF8",
        ),
        (
            "3 · Datos y Secretos" if es else "3 · Data & Secrets",
            "Fuga de Claves y Scraping" if es else "API Key Exposure & Bucket Scraping",
            "Exposición en claro o buckets públicos" if es else "Plaintext leakage or public media indexing",
            "Bóveda AES-256-GCM + Signed URLs" if es else "AES-256-GCM Vault + Signed GET URLs",
            "Nonces aleatorios, AAD y Storage privado" if es else "Random nonces, AAD & private Cloud Storage access",
            "Cero Fugas en Claro" if es else "Zero Plaintext Leaks",
            "Nunca devuelve secretos ni claves" if es else "Never returns raw secrets or unmasked keys",
            "gcp_secrets",
            "#A855F7",
        ),
        (
            "4 · IA y Sandbox" if es else "4 · AI & Sandbox",
            "Prompt Injection, XSS y SSRF" if es else "Prompt Injection, XSS & SSRF",
            "Prompts maliciosos o HTML no fiable" if es else "Malicious visitor prompts or untrusted HTML",
            "Guardarraíl + nh3 + VPC Demo" if es else "Scope Guardrail + nh3 + Demo VPC",
            "System 1 <allowed_task>, Rust nh3 y deny-all" if es else "System 1 <allowed_task>, Rust sanitizer & deny-all subnet",
            "Impacto Contenido" if es else "Contained Blast Radius",
            "La demo tiene 0 roles IAM y 0 secretos" if es else "Demo has 0 IAM roles & 0 secret access",
            "shield_lock",
            "#F59E0B",
        ),
    ]

    row_y = 194
    row_h = 132
    row_gap = 18

    for idx, (layer, t_title, t_sub, d_title, d_sub, g_title, g_sub, icon, accent) in enumerate(rows):
        c.add_rect(48, row_y, 360, row_h, rx=14, fill="#1E1620", stroke="#9F1239", stroke_width=1.4, shadow=True, group=f"r{idx}", label=t_title)
        c.add_pill(layer, 134, row_y + 28, fill="#881337", text_color="#FFE4E6", font_size=11, height=22, min_w=146)
        c.add_text(t_title, 70, row_y + 66, max_w=320, font_size=15, weight=700, fill="#FFF1F2")
        c.add_text(t_sub, 70, row_y + 92, max_w=320, font_size=12.5, weight=500, fill="#FDA4AF")

        c.add_rect(456, row_y, 510, row_h, rx=14, fill="#162033", stroke=accent, stroke_width=1.6, shadow=True, group=f"r{idx}", label=d_title)
        c.add_icon(icon, 478, row_y + 42, 46)
        c.add_text(d_title, 540, row_y + 52, max_w=410, font_size=16, weight=700, fill="#F8FAFC")
        c.add_text(d_sub, 540, row_y + 78, max_w=410, font_size=12.5, weight=500, fill="#CBD5E1")

        c.add_rect(1014, row_y, 378, row_h, rx=14, fill="#0D2622", stroke="#10B981", stroke_width=1.5, shadow=True, group=f"r{idx}", label=g_title)
        c.add_icon("shield_green", 1034, row_y + 44, 42)
        c.add_text(g_title, 1090, row_y + 54, max_w=286, font_size=15, weight=700, fill="#ECFDF5")
        c.add_text(g_sub, 1090, row_y + 78, max_w=286, font_size=12, weight=500, fill="#6EE7B7")

        mid_y = row_y + row_h / 2
        c.add_arrow([(408, mid_y), (456, mid_y)], color="#FB7185", width=2.4)
        c.add_arrow([(966, mid_y), (1014, mid_y)], color="#34D399", width=2.4)

        row_y += row_h + row_gap

    c.add_rect(48, 788, 1344, 62, rx=14, fill="#162033", stroke="#334155", stroke_width=1.2)
    badges = [
        ("OIDC Fail-Closed" if es else "Fail-Closed OIDC", 216, "#818CF8"),
        ("Cabeceras CSP + HSTS" if es else "Strict CSP + HSTS Headers", 536, "#38BDF8"),
        ("Bloqueo IP Anti-SSRF" if es else "Anti-SSRF IP Blocking", 884, "#F59E0B"),
        ("Escáneres CI (Bandit/Trivy)" if es else "CI Security Gates (Bandit/Trivy)", 1216, "#10B981"),
    ]
    for label, cx, col in badges:
        c.add_pill(label, cx, 819, fill="#1E293B", text_color="#F8FAFC", stroke=col, font_size=12, height=34, min_w=220)

    return c


# ---------------------------------------------------------------------------
# Diagram 05 — Light Editorial Theme · Side-by-Side VS FinOps Cost Comparison
# ---------------------------------------------------------------------------
def render_05_finops_zero_cost(lang: Lang = "en") -> SvgCanvas:
    es = lang == "es"
    c = SvgCanvas("05-finops-0-dollar-architecture", 1440, 890, "#F8FAFC", "light")
    c.add_header(
        eyebrow="05 · FinOps e Ingeniería de Costes" if es else "05 · FinOps & Cost Engineering",
        title_prefix="Stack Cloud de Pago" if es else "Paid Cloud Stack",
        title_highlight="VS $0/mes" if es else "VS $0/mo",
        title_suffix="Always-Free",
        subtitle=(
            "Sustituciones arquitectónicas que reemplazan cuotas fijas mensuales por escalado a cero y caché edge."
            if es
            else "Architectural substitutions that replace fixed monthly infrastructure fees with scale-to-zero and edge caching."
        ),
        accent="#059669",
        highlight_fill="#059669",
    )

    c.add_rect(48, 138, 600, 74, rx=16, fill="#FFF1F2", stroke="#FB7185", stroke_width=1.6, shadow=True, group="top", label="Paid Stack")
    c.add_text("STACK CLOUD CONVENCIONAL" if es else "TRADITIONAL PAID CLOUD STACK", 76, 168, max_w=380, font_size=13, weight=800, fill="#9F1239", letter_spacing=0.9)
    c.add_text(
        "Instancias fijas, SQL gestionado y balanceador ALB" if es else "Fixed instances, managed SQL & ALB uptime charges",
        76,
        191,
        max_w=390,
        font_size=12.5,
        weight=500,
        fill="#BE123C",
    )
    c.add_pill("~$90 / mes" if es else "~$90 / month", 554, 175, fill="#E11D48", font_size=13, height=34, min_w=132)

    c.add_rect(792, 138, 600, 74, rx=16, fill="#ECFDF5", stroke="#10B981", stroke_width=1.6, shadow=True, group="top", label="Free Stack")
    c.add_text("ARQUITECTURA AWB ALWAYS-FREE" if es else "AWB ALWAYS-FREE ARCHITECTURE", 820, 168, max_w=380, font_size=13, weight=800, fill="#065F46", letter_spacing=0.9)
    c.add_text(
        "Serverless a cero, caché edge y proceso en cliente" if es else "Scale-to-zero serverless, edge cache & client offload",
        820,
        191,
        max_w=390,
        font_size=12.5,
        weight=500,
        fill="#047857",
    )
    c.add_pill("$0.00 / mes" if es else "$0.00 / month", 1298, 175, fill="#059669", font_size=13, height=34, min_w=132)

    c.layers.append('<circle cx="720" cy="175" r="30" fill="#0F172A" stroke="#FFFFFF" stroke-width="4"/>')
    c.add_text("VS", 720, 182, max_w=50, font_size=18, weight=900, fill="#FFFFFF", anchor="middle", track=False)

    comparisons = [
        (
            "1. Base de Datos y Vectores" if es else "1. Database & Vectors",
            "Cloud SQL + Vector DB",
            "~$25/mes" if es else "~$25/mo",
            185,
            "Firestore Native + Vector Search",
            "$0/mes · 1 GiB Gratis" if es else "$0/mo · Free 1 GiB",
            "gcp_firestore",
        ),
        (
            "2. Borde y Balanceador" if es else "2. Edge & Load Balancer",
            "GCP External ALB",
            "~$18/mes" if es else "~$18/mo",
            142,
            "Cloudflare Worker LB + Caché" if es else "Cloudflare Worker LB + Cache",
            "$0/mes · 100k req/día" if es else "$0/mo · 100k req/day",
            "cloudflare",
        ),
        (
            "3. Cómputo y Red" if es else "3. Compute & Networking",
            "VMs Fijas + VPC Connector" if es else "Always-On VMs + VPC Connector",
            "~$25/mes" if es else "~$25/mo",
            185,
            "Cloud Run Min=0 + Direct VPC",
            "$0/mes · Escala a 0" if es else "$0/mo · Scale-to-Zero",
            "gcp_cloud_run",
        ),
        (
            "4. PDF y Traducción" if es else "4. PDF & Localization",
            "Contenedor TeXLive + LLM i18n" if es else "TeXLive Container + LLM i18n",
            "~$15/mes" if es else "~$15/mo",
            122,
            "PDF Navegador + Translate" if es else "Browser PDF + Cloud Translate",
            "$0/mes · Cliente" if es else "$0/mo · Client Offload",
            "pdf_doc",
        ),
        (
            "5. IA y Observabilidad" if es else "5. AI & Observability",
            "LLM Para Todo + APM Pago" if es else "LLM For All + Paid APM",
            "~$10+/mes" if es else "~$10+/mo",
            96,
            "System 1 + Grafana Free Tier",
            "$0/mes · Capa Gratis" if es else "$0/mo · Free Quotas",
            "ai_decision",
        ),
    ]

    ry = 234
    rh = 90
    rgap = 14
    for idx, (cat, old_name, old_cost, bar_w, new_name, new_cost, icon) in enumerate(comparisons):
        c.add_rect(48, ry, 600, rh, rx=14, fill="#FFFFFF", stroke="#FECDD3", stroke_width=1.4, shadow=True, group=f"cmp{idx}", label=old_name)
        c.add_text(cat.upper(), 72, ry + 26, max_w=240, font_size=11, weight=800, fill="#94A3B8", letter_spacing=0.8)
        c.add_text(old_name, 72, ry + 54, max_w=310, font_size=15, weight=700, fill="#1E293B")
        c.add_rect(438, ry + 26, bar_w, 34, rx=8, fill="#FFE4E6", stroke="#FB7185", stroke_width=1.2)
        c.add_text(old_cost, 438 + bar_w / 2, ry + 48, max_w=bar_w - 8, font_size=13, weight=800, fill="#BE123C", anchor="middle")

        c.add_arrow([(654, ry + rh / 2), (784, ry + rh / 2)], color="#059669", width=2.4)
        c.add_pill("Sustituido" if es else "Replaced by", 718, ry + rh / 2, fill="#E2E8F0", text_color="#334155", font_size=10.5, height=22, min_w=84)

        c.add_rect(792, ry, 600, rh, rx=14, fill="#FFFFFF", stroke="#6EE7B7", stroke_width=1.5, shadow=True, group=f"cmp{idx}", label=new_name)
        c.add_icon(icon, 812, ry + 24, 42)
        c.add_text(new_name, 870, ry + 42, max_w=310, font_size=15.5, weight=700, fill="#064E3B")
        c.add_text("Cero facturación fija en reposo" if es else "Zero fixed idle billing", 870, ry + 64, max_w=280, font_size=12, weight=500, fill="#047857")
        c.add_pill(new_cost, 1288, ry + 45, fill="#059669", font_size=12, height=32, min_w=166)

        ry += rh + rgap

    c.add_rect(48, 768, 1344, 88, rx=16, fill="#0F172A", stroke="#334155", stroke_width=1.4, shadow=True)
    c.add_text(
        "FRENOS AUTOMÁTICOS DE COSTE" if es else "AUTOMATED COST GUARDRAILS",
        76,
        797,
        max_w=300,
        font_size=12,
        weight=800,
        fill="#34D399",
        letter_spacing=1.1,
    )
    c.add_text(
        "Protección integrada frente a picos de gasto y bots" if es else "Built-in protection against billing surprises & bot abuse",
        76,
        821,
        max_w=420,
        font_size=12.5,
        weight=500,
        fill="#94A3B8",
    )
    guardrails = [
        ("Caché Stale 24h" if es else "24h Stale Edge Cache", 620, "#0EA5E9"),
        ("Purga Borradores 7d" if es else "7-Day Draft Auto-Purge", 826, "#8B5CF6"),
        ("Filtro Bots Analítica" if es else "Bot Analytics Skip", 1024, "#F59E0B"),
        ("Alerta $2 -> Telegram" if es else "$2 Budget -> Telegram", 1228, "#10B981"),
    ]
    for label, cx, col in guardrails:
        c.add_pill(label, cx, 812, fill="#1E293B", text_color="#F8FAFC", stroke=col, font_size=12, height=34, min_w=176)

    return c


# ---------------------------------------------------------------------------
# Diagram 06 — Dark Theme · Linear CI/CD Pipeline + 3 Chaos Experiments & SRE
# ---------------------------------------------------------------------------
def render_06_devsecops_chaos(lang: Lang = "en") -> SvgCanvas:
    es = lang == "es"
    c = SvgCanvas("06-devsecops-ci-cd-and-chaos", 1440, 880, "#0B1120", "dark")
    c.add_header(
        eyebrow="06 · DevSecOps, Chaos Engineering y SRE" if es else "06 · DevSecOps, Chaos Engineering & SRE",
        title_prefix="CI/CD Keyless," if es else "Keyless CI/CD,",
        title_highlight="Chaos Testing",
        title_suffix="y Observabilidad" if es else "& Observability",
        subtitle=(
            "Puertas automáticas de seguridad antes del despliegue, tres pruebas Locust y telemetría a coste cero."
            if es
            else "Automated security gates before deploy, three Locust resilience drills, and zero-cost telemetry."
        ),
        accent="#EC4899",
        highlight_fill="#6366F1",
    )

    c.add_rect(48, 140, 1344, 194, rx=18, fill="#111C31", stroke="#334155", stroke_width=1.5)
    c.add_text(
        "PIPELINE DE ENTREGA AUTOMATIZADO (GITHUB ACTIONS · WIF OIDC KEYLESS)" if es else "AUTOMATED DELIVERY PIPELINE (GITHUB ACTIONS · KEYLESS WIF OIDC)",
        72,
        168,
        max_w=720,
        font_size=12,
        weight=800,
        fill="#818CF8",
        letter_spacing=1.1,
    )

    stages = [
        ("Código y Contrato" if es else "Code & Contract", "Paridad OpenAPI 3.1" if es else "OpenAPI 3.1 Parity", "github", "#6366F1"),
        ("Escáneres Seguridad" if es else "Security Scans", "Gitleaks · Bandit · Trivy", "shield_lock", "#EC4899"),
        ("Tests Multi-Stack" if es else "Multi-Stack QA", "Pytest · Astro · Flutter", "code_block", "#0EA5E9"),
        ("Auth OIDC Keyless" if es else "Keyless OIDC Auth", "WIF fijado a main" if es else "WIF Pinned to main", "gcp_iam", "#F59E0B"),
        ("Despliegue Multi-Cloud" if es else "Multi-Cloud Deploy", "Cloud Run · Terraform", "rocket", "#10B981"),
    ]
    sw = 228
    sgap = 38
    sx0 = 72
    for idx, (stitle, ssub, icon, accent) in enumerate(stages, start=1):
        sx = sx0 + (idx - 1) * (sw + sgap)
        c.add_rect(sx, 188, sw, 122, rx=14, fill="#1E293B", stroke=accent, stroke_width=1.5, shadow=True, group="cicd", label=stitle)
        c.add_icon(icon, sx + 16, 204, 38)
        c.add_text(stitle, sx + 16, 266, max_w=sw - 32, font_size=14.5, weight=700, fill="#F8FAFC")
        c.add_text(ssub, sx + 16, 288, max_w=sw - 32, font_size=12, weight=500, fill="#94A3B8")
        c.add_step_circle(idx, sx + sw - 22, 206, accent, r=12)
        if idx < len(stages):
            c.add_arrow([(sx + sw + 2, 249), (sx + sw + sgap - 2, 249)], color="#64748B", width=2.4)

    c.add_rect(48, 362, 886, 482, rx=18, fill="#161422", stroke="#E11D48", stroke_width=1.5, shadow=True)
    c.add_text(
        "3 EXPERIMENTOS CHAOS CON LOCUST (FALLO -> DEFENSA -> RESULTADO)" if es else "3 LOCUST CHAOS EXPERIMENTS (FAULT -> DEFENSE -> VERIFIED OUTCOME)",
        74,
        392,
        max_w=780,
        font_size=12,
        weight=800,
        fill="#FB7185",
        letter_spacing=1.1,
    )
    c.add_text(
        "Valida resiliencia ante picos de tráfico, caída de IA local y errores de servidor"
        if es
        else "Proves resilience under load spikes, AI provider outages, and server errors",
        74,
        414,
        max_w=780,
        font_size=12.5,
        weight=500,
        fill="#CBD5E1",
    )

    chaos_rows = [
        (
            "Pico de Tráfico" if es else "Traffic Flood",
            "Ráfaga de carga simulada" if es else "Simulated burst load",
            "Rate Limit + Caché" if es else "Rate Limit + Cache",
            "Borde absorbe y limita IP" if es else "Edge absorbs & caps IP",
            "Corte HTTP 429 (0 Caídas)" if es else "HTTP 429 Cutoff (0 Crashes)",
        ),
        (
            "Apagón IA Local" if es else "Local AI Blackout",
            "Modelo primario caído" if es else "Primary model unreachable",
            "Circuit Breaker",
            "Failover a pool cloud" if es else "Auto-failover to Cloud pool",
            "0 Errores 5xx" if es else "0 Server 5xx Errors",
        ),
        (
            "Fallo 500 Inyectado" if es else "Injected 500 Fault",
            "Error backend simulado" if es else "Simulated backend failure",
            "Hook Alerta SRE" if es else "SRE Alert Hook",
            "Log estructurado + aviso" if es else "Structured log & trigger",
            "Alerta Telegram Inmediata" if es else "Instant Telegram Alert",
        ),
    ]
    cy = 440
    ch = 114
    cgap = 20
    for idx, (f_title, f_sub, d_title, d_sub, outcome) in enumerate(chaos_rows):
        c.add_rect(72, cy, 838, ch, rx=14, fill="#1E293B", stroke="#334155", stroke_width=1.2)
        c.add_rect(86, cy + 16, 232, 82, rx=10, fill="#2A121B", stroke="#E11D48", stroke_width=1.2, group=f"ch{idx}", label=f_title)
        c.add_icon("chaos_bug", 98, cy + 38, 36)
        c.add_text(f_title, 144, cy + 48, max_w=166, font_size=14, weight=700, fill="#FFE4E6")
        c.add_text(f_sub, 144, cy + 70, max_w=166, font_size=11.5, weight=500, fill="#FDA4AF")

        c.add_arrow([(318, cy + 57), (354, cy + 57)], color="#FB7185", width=2.2)

        c.add_rect(356, cy + 16, 250, 82, rx=10, fill="#0F223A", stroke="#38BDF8", stroke_width=1.2, group=f"ch{idx}", label=d_title)
        c.add_icon("shield_green", 368, cy + 38, 36)
        c.add_text(d_title, 414, cy + 48, max_w=184, font_size=14, weight=700, fill="#F0F9FF")
        c.add_text(d_sub, 414, cy + 70, max_w=184, font_size=11.5, weight=500, fill="#93C5FD")

        c.add_arrow([(606, cy + 57), (642, cy + 57)], color="#34D399", width=2.2)

        c.add_rect(644, cy + 16, 250, 82, rx=10, fill="#0D2622", stroke="#10B981", stroke_width=1.3, group=f"ch{idx}", label=outcome)
        c.add_text("RESULTADO VERIFICADO" if es else "VERIFIED RESULT", 769, cy + 42, max_w=220, font_size=10.5, weight=800, fill="#6EE7B7", anchor="middle", letter_spacing=0.9)
        c.add_text(outcome, 769, cy + 68, max_w=230, font_size=13.5, weight=800, fill="#ECFDF5", anchor="middle")

        cy += ch + cgap

    c.add_rect(964, 362, 428, 482, rx=18, fill="#111C31", stroke="#0EA5E9", stroke_width=1.5, shadow=True)
    c.add_text("OBSERVABILIDAD Y SRE A $0/MES" if es else "$0/MO OBSERVABILITY & SRE", 990, 392, max_w=380, font_size=12, weight=800, fill="#38BDF8", letter_spacing=1.1)
    c.add_text("Telemetría sin cookies y alertas inmediatas" if es else "Cookieless telemetry & instant incident alerts", 990, 414, max_w=380, font_size=12.5, weight=500, fill="#CBD5E1")

    obs_cards = [
        ("Logs y Métricas Estruct." if es else "Structured Logs & Metrics", "Telemetría privada sin cookies" if es else "Cookieless privacy-safe visitor metrics", "gcp_monitoring", 440, "#38BDF8"),
        ("Grafana Cloud Free Tier", "IAM solo lectura (10k series / 50GB)" if es else "Read-only IAM (10k series / 50GB free)", "grafana", 580, "#F97316"),
        ("Alertas SRE Telegram" if es else "Telegram SRE Alerts", "Fallos, auditoría MCP y coste" if es else "Failures, MCP audit & budget alerts", "telegram", 720, "#10B981"),
    ]
    for idx, (title, sub, icon, y, accent) in enumerate(obs_cards):
        c.add_rect(990, y, 376, 102, rx=14, fill="#1E293B", stroke=accent, stroke_width=1.5, shadow=True, group="obs", label=title)
        c.add_icon(icon, 1008, y + 29, 44)
        c.add_text(title, 1066, y + 44, max_w=286, font_size=15, weight=700, fill="#F8FAFC")
        c.add_text(sub, 1066, y + 67, max_w=286, font_size=12, weight=500, fill="#94A3B8")
        if idx < len(obs_cards) - 1:
            c.add_arrow([(1178, y + 102), (1178, y + 140)], color="#38BDF8", width=2.2)

    return c


RENDERERS = (
    render_01_system_overview,
    render_02_dual_inference,
    render_03_agentic_harness,
    render_04_security_zero_bearer,
    render_05_finops_zero_cost,
    render_06_devsecops_chaos,
)


def _boxes_overlap(a: BoxRecord, b: BoxRecord, pad: float = 2.0) -> bool:
    return not (
        a.x + a.w <= b.x + pad
        or b.x + b.w <= a.x + pad
        or a.y + a.h <= b.y + pad
        or b.y + b.h <= a.y + pad
    )


def _segments_cross(a: SegmentRecord, b: SegmentRecord) -> bool:
    """Return True if an orthogonal horizontal segment properly crosses a vertical segment."""
    a_h = abs(a.y1 - a.y2) < 1e-3
    b_v = abs(b.x1 - b.x2) < 1e-3
    if not (a_h and b_v):
        return False
    ax_lo, ax_hi = sorted((a.x1, a.x2))
    by_lo, by_hi = sorted((b.y1, b.y2))
    return (ax_lo + 1.5 < b.x1 < ax_hi - 1.5) and (by_lo + 1.5 < a.y1 < by_hi - 1.5)


def verify_canvas(canvas: SvgCanvas, svg_text: str) -> list[str]:
    errors: list[str] = []

    # 1. XML syntax validation via expat
    parser = expat.ParserCreate()
    try:
        parser.Parse(svg_text.encode("utf-8"), True)
    except expat.ExpatError as exc:
        errors.append(f"{canvas.slug}: invalid XML: {exc}")

    # 2. Forbidden terms check
    lowered = svg_text.lower()
    for term in FORBIDDEN_TERMS:
        if term in lowered:
            errors.append(f"{canvas.slug}: forbidden term '{term}' present")

    # 3. Bounds & non-overlap checks within sibling groups
    by_group: dict[str, list[BoxRecord]] = {}
    for box in canvas.boxes:
        if box.x < 0 or box.y < 0 or box.x + box.w > canvas.width or box.y + box.h > canvas.height:
            errors.append(f"{canvas.slug}: box '{box.label}' exceeds canvas bounds")
        by_group.setdefault(box.group, []).append(box)

    for grp, items in by_group.items():
        for i, a in enumerate(items):
            for b in items[i + 1 :]:
                if _boxes_overlap(a, b):
                    errors.append(f"{canvas.slug}: overlap in group '{grp}' between '{a.label}' and '{b.label}'")

    # 4. Orthogonal segment crossing check
    for i, a in enumerate(canvas.segments):
        for j, b in enumerate(canvas.segments):
            if i != j and _segments_cross(a, b):
                errors.append(
                    f"{canvas.slug}: crossing segments ({a.x1},{a.y1})->({a.x2},{a.y2}) "
                    f"and ({b.x1},{b.y1})->({b.x2},{b.y2})"
                )

    # 5. Conservative text-fit checks
    for tr in canvas.texts:
        est_w = len(tr.text) * tr.font_size * 0.56
        if est_w > tr.max_w:
            errors.append(
                f"{canvas.slug}: text '{tr.text}' estimated width {est_w:.1f}px exceeds max_w {tr.max_w:.1f}px"
            )

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate and verify bilingual (EN + ES) bespoke SVG architecture diagrams.")
    parser.add_argument("--verify", action="store_true", help="Run XML, overlap, bounds, and text-fit verification.")
    args = parser.parse_args()

    locales: tuple[Lang, ...] = ("en", "es")
    all_errors: list[str] = []
    total_count = 0

    for lang in locales:
        out_dir = DIAGRAMS_DIR if lang == "en" else DIAGRAMS_DIR / "es"
        out_dir.mkdir(parents=True, exist_ok=True)
        for render_fn in RENDERERS:
            canvas = render_fn(lang)
            svg_text = canvas.to_svg()
            out_path = out_dir / f"{canvas.slug}.svg"
            out_path.write_text(svg_text, encoding="utf-8")
            total_count += 1
            if args.verify:
                errs = verify_canvas(canvas, svg_text)
                all_errors.extend(f"[{lang}] {err}" for err in errs)

    if args.verify:
        if all_errors:
            for err in all_errors:
                print(f"VERIFY ERROR: {err}", file=sys.stderr)
            return 1
        print(
            f"VERIFIED OK: {total_count} bespoke SVG diagrams "
            f"({len(RENDERERS)} EN + {len(RENDERERS)} ES) passed XML, bounds, overlap, and text-fit checks."
        )
    else:
        print(f"Generated {total_count} bespoke SVG diagrams in {DIAGRAMS_DIR} (EN + ES).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
