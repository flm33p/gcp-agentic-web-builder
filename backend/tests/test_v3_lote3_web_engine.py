"""Guardrail and contract parity tests for Lote 3 v3 (Hybrid Web Engine)."""

from __future__ import annotations

import json
import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
WEB_ENGINE = REPO_ROOT / "web_engine"


def _read_web(rel_path: str) -> str:
    return (WEB_ENGINE / rel_path).read_text(encoding="utf-8")


def test_lote3_modules_and_islands_exist() -> None:
    """All Lote 3 modules and hybrid island components must exist."""
    expected = (
        "src/lib/hybrid-section.ts",
        "src/lib/evaluator-helpers.ts",
        "src/lib/markdown.ts",
        "src/lib/latex-wasm.ts",
        "src/lib/catalog-helpers.ts",
        "src/components/islands/HybridSectionRenderer.tsx",
        "src/components/islands/FilterableCardGrid.tsx",
        "src/components/islands/SemaphoreEvaluator.tsx",
        "src/components/islands/RagSynthesisBox.tsx",
        "src/components/islands/MediaGalleryIsland.tsx",
        "src/components/islands/ThemeLocaleToolbar.tsx",
        "src/components/islands/SiteExperience.tsx",
    )
    for rel in expected:
        assert (WEB_ENGINE / rel).is_file(), f"Missing Lote 3 file: {rel}"


def test_same_origin_proxy_and_no_offline_mock_or_print() -> None:
    """Ensure browser code never uses offlinePreviewAction, window.print(), or direct backend URLs."""
    api_client = _read_web("src/lib/api-client.ts")
    assert "offlinePreviewAction" not in api_client
    assert "Vista previa offline" not in api_client
    assert "resolveMediaProxyUrl" in api_client
    assert "throwOnError" in api_client

    gcp_oidc = _read_web("src/lib/gcp-oidc.ts")
    assert "content-encoding" in gcp_oidc
    assert "content-length" in gcp_oidc

    media_route = _read_web("src/pages/api/sites/[site_id]/media/[asset_id].ts")
    assert "export const GET" in media_route
    assert "export const HEAD" in media_route
    assert "proxyDataPlaneRequest" in media_route

    for astro_page in ("src/pages/index.astro", "src/pages/sites/[site_id].astro"):
        src = _read_web(astro_page)
        assert "publicApiBaseUrl" not in src
        assert "apiBaseUrl={" not in src
        assert "buildBackendAuthHeaders" in src

    for island in (
        "src/components/islands/SiteExperience.tsx",
        "src/components/islands/FilterableCardGrid.tsx",
        "src/components/islands/SemaphoreEvaluator.tsx",
        "src/components/islands/RagSynthesisBox.tsx",
        "src/components/islands/SandboxIframeBlock.tsx",
        "src/components/islands/MediaGalleryIsland.tsx",
    ):
        src = _read_web(island)
        assert "window.print" not in src, f"Forbidden window.print in {island}"
        assert "zero_tokens_badge" not in src, f"Internal badge leaked in {island}"
        assert "data_plane_isolated" not in src, f"Internal badge leaked in {island}"
        assert "sandbox_notice" not in src, f"Internal badge leaked in {island}"
        assert "output_tokens=" not in src, f"Internal telemetry leaked in {island}"
        assert "apiBaseUrl" not in src, f"Direct browser apiBaseUrl prop remained in {island}"


def test_hybrid_renderer_dynamic_styles_ab_evaluator_latex_and_catalog() -> None:
    """Verify key Lote 3 capabilities across web_engine components."""
    site_exp = _read_web("src/components/islands/SiteExperience.tsx")
    assert "HybridSectionRenderer" in site_exp
    assert "getSelectableStyles" in site_exp

    toolbar = _read_web("src/components/islands/ThemeLocaleToolbar.tsx")
    assert "show_theme_selector" in toolbar
    assert "--refero-active-bg" in toolbar
    assert "--refero-active-text" in toolbar

    styles_refero = _read_web("src/lib/styles-refero.ts")
    assert "contrastRatio" in styles_refero
    assert "pickAccessibleTextColor" in styles_refero
    assert "getSelectableStyles" in styles_refero

    evaluator = _read_web("src/components/islands/SemaphoreEvaluator.tsx")
    assert "supports_comparison" in evaluator
    assert "comparison_decision_answers" in evaluator
    assert "comparison_winner" in evaluator
    assert "formatCriterionLabel" in evaluator

    rag_box = _read_web("src/components/islands/RagSynthesisBox.tsx")
    assert "parseMarkdownBlocks" in rag_box
    assert "compileLatexToPdf" in rag_box
    assert "latex_pdf_mode" in rag_box
    assert "download_tex_cta" in rag_box

    grid = _read_web("src/components/islands/FilterableCardGrid.tsx")
    assert "normalizeCatalogCard" in grid
    assert "filterCatalogItems" in grid
    assert "throwOnError: true" in grid


def test_typescript_relative_imports_and_verbatim_module_syntax() -> None:
    """Ensure all relative imports in web_engine use .ts/.tsx extensions and exist on disk."""
    import_re = re.compile(r"""from\s+["'](\.[^"']+)["']""")
    ts_files = [
        *WEB_ENGINE.glob("src/**/*.ts"),
        *WEB_ENGINE.glob("src/**/*.tsx"),
        *WEB_ENGINE.glob("tests/**/*.ts"),
    ]
    for ts_file in ts_files:
        text = ts_file.read_text(encoding="utf-8")
        assert "React." not in text, f"Avoid React.* namespace under verbatimModuleSyntax in {ts_file}"
        for match in import_re.finditer(text):
            rel_target = match.group(1)
            if rel_target.endswith(".css") or rel_target.endswith(".js"):
                continue
            assert rel_target.endswith((".ts", ".tsx")), (
                f"Relative import '{rel_target}' in {ts_file} must end with .ts or .tsx for Deno"
            )
            resolved = (ts_file.parent / rel_target).resolve()
            if "../../infra/" in rel_target:
                continue
            assert resolved.is_file(), f"Broken import '{rel_target}' in {ts_file}"


def test_openapi_lote3_fields_present_in_ts_and_backend_contract() -> None:
    """Verify Lote 3 SiteSpec/Component/Action fields match between backend/openapi.json and openapi.ts."""
    schema = json.loads((REPO_ROOT / "backend" / "openapi.json").read_text(encoding="utf-8"))
    ts_src = _read_web("src/types/openapi.ts")

    schemas = schema["components"]["schemas"]
    for field in ("html_template_es", "html_template_en", "slot_ids"):
        assert field in schemas["PageSectionSpec"]["properties"]
        assert field in ts_src
    for field in ("show_theme_selector", "available_styles"):
        assert field in schemas["SiteSpec"]["properties"]
        assert field in ts_src
    for field in ("evaluator_input_schema", "rag_mode", "latex_pdf_mode"):
        assert field in schemas["ComponentSpec"]["properties"]
        assert field in ts_src
    for field in ("comparison_decision_answers", "comparison_winner", "rag_mode", "latex_source"):
        assert field in schemas["VisitorAIActionResponse"]["properties"]
        assert field in ts_src
