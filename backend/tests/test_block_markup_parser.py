"""Tests for delimited HTML/CSS layout parser and surgical patch parser."""

from __future__ import annotations

from app.schemas.common import PageBlockKind
from app.schemas.site_spec import PageBlockSpec
from app.services.block_markup_parser import (
    format_blocks_as_delimited,
    parse_delimited_layout_response,
    parse_delimited_patch_response,
)


def test_parse_delimited_layout_extracts_meta_blocks_slots_and_sandbox() -> None:
    raw = """```html
<!-- AWB_META
{
  "i18n": {"es": {"site_title": "Mi Estudio", "hero_headline": "Hola", "hero_subtitle": "Sub", "meta_description": "Desc"}},
  "section_titles": {"es": {"cat-1": "Proyectos"}}
}
-->

<!-- AWB_BLOCK id="hero" kind="free_html" -->
<style>
.awb-hero { padding-top: 2rem; }
</style>
<header class="awb-hero"><h1 class="awb-title" data-awb-fx="blur-text">Hola</h1></header>
<!-- /AWB_BLOCK -->

<!-- AWB_SLOT section_id="cat-1" -->

<!-- AWB_SANDBOX id="viz-1" title="Demo Canvas" frameless="true" height_px="320" -->
<!doctype html><html><body><canvas></canvas></body></html>
<!-- /AWB_SANDBOX -->
```"""
    parsed = parse_delimited_layout_response(raw, default_locale="es")
    assert parsed["i18n"]["es"]["site_title"] == "Mi Estudio"
    assert parsed["section_titles"]["es"]["cat-1"] == "Proyectos"
    blocks = parsed["blocks"]
    assert len(blocks) == 3
    assert blocks[0]["block_id"] == "hero"
    assert blocks[0]["kind"] == PageBlockKind.FREE_HTML.value
    assert 'data-awb-fx="blur-text"' in blocks[0]["html_i18n"]["es"]
    assert ".awb-hero" in blocks[0]["scoped_css"]
    assert blocks[1]["kind"] == PageBlockKind.SPECIAL_SLOT.value
    assert blocks[1]["slot_section_id"] == "cat-1"
    assert blocks[2]["kind"] == PageBlockKind.SANDBOX_IFRAME.value
    assert blocks[2]["title_es"] == "Demo Canvas"
    assert blocks[2]["height_px"] == 320


def test_parse_delimited_layout_recovers_unclosed_trailing_block() -> None:
    raw = """<!-- AWB_BLOCK id="hero" kind="free_html" -->
<header class="awb-hero"><h1>Hero</h1></header>
<!-- /AWB_BLOCK -->
<!-- AWB_BLOCK id="tail" kind="free_html" -->
<section class="awb-section"><p>Trailing content"""
    parsed = parse_delimited_layout_response(raw, default_locale="es")
    assert len(parsed["blocks"]) == 2
    assert parsed["blocks"][1]["block_id"] == "tail"
    assert "Trailing content" in parsed["blocks"][1]["html_i18n"]["es"]


def test_parse_delimited_layout_json_fallback() -> None:
    raw = '{"i18n": {"es": {"site_title": "JSON Fallback"}}, "blocks": [{"block_id": "hero", "kind": "free_html", "html_i18n": {"es": "<p>Hola</p>"}}]}'
    parsed = parse_delimited_layout_response(raw, default_locale="es")
    assert parsed["i18n"]["es"]["site_title"] == "JSON Fallback"
    assert parsed["blocks"][0]["block_id"] == "hero"


def test_parse_delimited_patch_operations_and_roundtrip_format() -> None:
    blocks = [
        PageBlockSpec(
            block_id="hero",
            kind=PageBlockKind.FREE_HTML,
            order=0,
            html_i18n={"es": "<header>Hero</header>"},
            scoped_css=".awb-hero { padding: 1rem; }",
        ),
        PageBlockSpec(
            block_id="slot-cat",
            kind=PageBlockKind.SPECIAL_SLOT,
            order=1,
            slot_section_id="cat",
        ),
    ]
    serialized = format_blocks_as_delimited(blocks, default_locale="es")
    assert '<!-- AWB_BLOCK id="hero" kind="free_html" -->' in serialized
    assert "<style>\n.awb-hero { padding: 1rem; }\n</style>" in serialized
    assert '<!-- AWB_SLOT id="slot-cat" section_id="cat" -->' in serialized

    patch_raw = """<!-- AWB_META {"hero_headline": "Nuevo Titulo"} -->
<!-- AWB_PATCH op="update" id="hero" -->
<style>.awb-hero { color: var(--awb-text); }</style>
<header class="awb-hero"><h1>Nuevo Titulo</h1></header>
<!-- /AWB_PATCH -->
<!-- AWB_PATCH op="insert" id="metrics" after="hero" kind="free_html" -->
<section class="awb-kpi-strip"><div data-awb-fx="count-up">99%</div></section>
<!-- /AWB_PATCH -->
<!-- AWB_PATCH op="delete" id="old-faq" -->
<!-- AWB_REORDER ids="hero,metrics,slot-cat" -->"""

    res = parse_delimited_patch_response(patch_raw)
    assert res.meta["hero_headline"] == "Nuevo Titulo"
    assert res.reorder_ids == ["hero", "metrics", "slot-cat"]
    assert [op.op for op in res.operations] == ["update", "insert", "delete"]
    assert res.operations[0].block_id == "hero"
    assert "color: var(--awb-text)" in res.operations[0].scoped_css
    assert res.operations[1].after == "hero"
    assert res.operations[2].block_id == "old-faq"
