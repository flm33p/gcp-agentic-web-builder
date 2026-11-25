"""Guardrail and static Dart audit tests for Reformulación v3 — Lote 4 (Admin Panel Flutter Web)."""

from __future__ import annotations

import re
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
ADMIN_PANEL = REPO_ROOT / "admin_panel"


def _read_admin(rel_path: str) -> str:
    return (ADMIN_PANEL / rel_path).read_text(encoding="utf-8")


def _strip_dart_comments_and_strings(source: str) -> str:
    """Remove Dart comments and string literals to verify balanced delimiters accurately."""
    out: list[str] = []
    i = 0
    n = len(source)
    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            while i < n and source[i] != "\n":
                i += 1
            continue
        if ch == "/" and nxt == "*":
            i += 2
            while i + 1 < n and not (source[i] == "*" and source[i + 1] == "/"):
                i += 1
            i += 2
            continue
        if ch in {"'", '"'}:
            quote = ch
            triple = source[i : i + 3] == quote * 3
            delim = quote * 3 if triple else quote
            i += len(delim)
            while i < n:
                if not triple and source[i] == "\\":
                    i += 2
                    continue
                if source[i : i + len(delim)] == delim:
                    i += len(delim)
                    break
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def test_lote4_google_identity_login_and_zero_bearer_or_cloudflare_edge() -> None:
    """Verify Google Identity Services login on studio., isolated Demo on builder., and zero bearer/cloudflare_edge."""
    index_html = _read_admin("web/index.html")
    assert "https://accounts.google.com/gsi/client" in index_html
    assert "__awbGoogleAuth" in index_html
    assert "requestIdToken" in index_html

    proxy_mjs = _read_admin("proxy/server.mjs")
    assert "Cross-Origin-Opener-Policy" in proxy_mjs
    assert "same-origin-allow-popups" in proxy_mjs

    login_view = _read_admin("lib/ui/features/auth/views/login_view.dart")
    assert "login_google_button" in login_view
    assert "Iniciar sesión con Google" in login_view
    assert "login_demo_button" in login_view
    assert "login_bearer_token" not in login_view

    auth_service = _read_admin("lib/data/services/auth_service.dart")
    assert "signInWithGoogleIdToken" in auth_service
    assert "signInDemo" in auth_service
    assert "isDemoHost" in auth_service
    assert "builder." in auth_service
    assert "bearerToken" not in auth_service

    for root in (ADMIN_PANEL / "lib", ADMIN_PANEL / "proxy", ADMIN_PANEL / "web"):
        for file_path in root.rglob("*"):
            if not file_path.is_file():
                continue
            text = file_path.read_text(encoding="utf-8", errors="ignore")
            assert "cloudflare_edge" not in text, f"Forbidden cloudflare_edge in {file_path}"
            assert "cloudflareEdge" not in text, f"Forbidden cloudflareEdge in {file_path}"
            assert "mcp_admin_token" not in text.lower(), f"Forbidden mcp_admin_token in {file_path}"


def test_lote4_widgets_catalog_global_sources_styles_and_latex_toggle() -> None:
    """Verify all Lote 4 widgets, expandable LLM fields, Catalog Editor, Global Sources, Custom Styles, and LaTeX tick."""
    expected_files = (
        "lib/ui/core/utils/google_identity_bridge.dart",
        "lib/ui/core/utils/google_identity_bridge_stub.dart",
        "lib/ui/core/utils/google_identity_bridge_web.dart",
        "lib/ui/core/utils/wcag_contrast.dart",
        "lib/ui/core/widgets/custom_style_creator_dialog.dart",
        "lib/ui/core/widgets/global_sources_panel.dart",
        "lib/ui/core/widgets/catalog_editor_panel.dart",
    )
    for rel in expected_files:
        assert (ADMIN_PANEL / rel).is_file(), f"Missing Lote 4 file: {rel}"

    admin_widgets = _read_admin("lib/ui/core/widgets/admin_widgets.dart")
    assert "class AdminExpandableTextField" in admin_widgets
    assert "deploymentTargetDisplayName" in admin_widgets

    theme_card = _read_admin("lib/ui/core/widgets/theme_preview_card.dart")
    assert "+ Nuevo Estilo" in theme_card
    assert "Mostrar selector de temas en la web pública" in theme_card
    assert "show_theme_selector_switch" in theme_card

    wizard_view = _read_admin("lib/ui/features/project_wizard/views/project_wizard_view.dart")
    assert "AdminExpandableTextField" in wizard_view
    assert "GlobalSourcesPanel" in wizard_view
    assert "ThemePreviewCard" in wizard_view

    designer_view = _read_admin("lib/ui/features/plan_designer/views/plan_designer_view.dart")
    assert "GlobalSourcesPanel" in designer_view
    assert "CatalogEditorPanel" in designer_view
    assert "AdminExpandableTextField" in designer_view
    assert "Modo Documento LaTeX / CV" in designer_view
    assert "rag_latex_pdf_mode_" in designer_view
    assert "attach_ref_files_" not in designer_view

    sites_view = _read_admin("lib/ui/features/sites/views/sites_view.dart")
    assert "CatalogEditorPanel" in sites_view
    assert "GlobalSourcesPanel" in sites_view
    assert "site_catalog_btn_" in sites_view
    assert "site_sources_btn_" in sites_view


def test_lote4_dart_static_audit_imports_delimiters_and_lints() -> None:
    """Static audit across all Dart files in admin_panel/lib and admin_panel/test."""
    import_re = re.compile(r"""^\s*(?:import|export)\s+['"]([^'"]+)['"]""", re.MULTILINE)
    dart_files = [
        *(ADMIN_PANEL / "lib").rglob("*.dart"),
        *(ADMIN_PANEL / "test").rglob("*.dart"),
    ]
    assert len(dart_files) >= 20

    pairs = {"(": ")", "{": "}", "[": "]"}
    closing = {v: k for k, v in pairs.items()}

    for dart_file in dart_files:
        text = dart_file.read_text(encoding="utf-8")
        assert ".withOpacity(" not in text, f"Deprecated withOpacity found in {dart_file}"

        for target in import_re.findall(text):
            if target.startswith("dart:") or target.startswith("package:"):
                if target.startswith("package:admin_panel/"):
                    rel = target.removeprefix("package:admin_panel/")
                    assert (ADMIN_PANEL / "lib" / rel).is_file(), (
                        f"Broken package import '{target}' in {dart_file}"
                    )
                continue
            resolved = (dart_file.parent / target).resolve()
            assert resolved.is_file(), f"Broken relative import '{target}' in {dart_file}"

        stripped = _strip_dart_comments_and_strings(text)
        stack: list[str] = []
        for ch in stripped:
            if ch in pairs:
                stack.append(ch)
            elif ch in closing:
                assert stack and stack[-1] == closing[ch], (
                    f"Unbalanced delimiter '{ch}' in {dart_file}"
                )
                stack.pop()
        assert not stack, f"Unclosed delimiters {stack} in {dart_file}"
