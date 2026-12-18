"""YouTube nocookie embed allowlist: canonical form in sanitizer, scoped exemption in validator."""

from __future__ import annotations

from app.services.harness_validator import validate_free_blocks_deterministic
from app.services.html_sanitizer import sanitize_free_html, strip_allowed_youtube_embeds

CANONICAL_EMBED = (
    '<iframe src="https://www.youtube-nocookie.com/embed/ZvbDVAlta4M" title="Demo video" '
    'loading="lazy" referrerpolicy="strict-origin-when-cross-origin" allowfullscreen '
    'style="aspect-ratio:16/9;width:100%;border:0"></iframe>'
)


def test_valid_youtube_embed_is_canonicalized() -> None:
    dirty = (
        '<section><h2>Video</h2>'
        '<iframe src="https://www.youtube-nocookie.com/embed/ZvbDVAlta4M?rel=0" width="560" height="315" '
        'onload="alert(1)" srcdoc="<script>x</script>" title=\'My  video "demo"\' allowfullscreen></iframe>'
        "<p>end</p></section>"
    )
    cleaned = sanitize_free_html(dirty)
    assert cleaned.count("<iframe") == 1
    assert 'src="https://www.youtube-nocookie.com/embed/ZvbDVAlta4M"' in cleaned
    assert "rel=0" not in cleaned
    assert 'loading="lazy"' in cleaned
    assert 'referrerpolicy="strict-origin-when-cross-origin"' in cleaned
    assert "allowfullscreen" in cleaned
    assert 'style="aspect-ratio:16/9;width:100%;border:0"' in cleaned
    assert "My video &quot;demo&quot;" in cleaned
    assert "onload" not in cleaned
    assert "srcdoc" not in cleaned
    assert "<script" not in cleaned
    assert "<p>end</p>" in cleaned


def test_non_allowlisted_iframes_are_stripped() -> None:
    dirty = (
        "<p>a</p>"
        '<iframe src="https://www.youtube.com/embed/ZvbDVAlta4M"></iframe>'
        '<iframe src="https://evil.example.com/embed/ZvbDVAlta4M"></iframe>'
        '<iframe src="http://www.youtube-nocookie.com/embed/ZvbDVAlta4M"></iframe>'
        '<iframe src="https://www.youtube-nocookie.com/watch?v=ZvbDVAlta4M"></iframe>'
        '<iframe srcdoc="<p>x</p>"></iframe>'
        "<p>b</p>"
    )
    cleaned = sanitize_free_html(dirty)
    assert "<iframe" not in cleaned
    assert "<p>a</p>" in cleaned
    assert "<p>b</p>" in cleaned


def test_multiple_valid_embeds_are_preserved() -> None:
    dirty = (
        '<iframe src="https://www.youtube-nocookie.com/embed/ZvbDVAlta4M" title="One"></iframe>'
        '<iframe src="https://www.youtube-nocookie.com/embed/HrS8dD29MtQ" title="Two"></iframe>'
    )
    cleaned = sanitize_free_html(dirty)
    assert cleaned.count("<iframe") == 2
    assert "ZvbDVAlta4M" in cleaned
    assert "HrS8dD29MtQ" in cleaned


def test_strip_allowed_youtube_embeds_only_removes_valid() -> None:
    html = CANONICAL_EMBED + '<iframe src="https://www.youtube.com/embed/ZvbDVAlta4M"></iframe>'
    stripped = strip_allowed_youtube_embeds(html)
    assert "youtube-nocookie" not in stripped
    assert "www.youtube.com/embed" in stripped


def _free_block(html_es: str) -> dict:
    return {
        "block_id": "video-block",
        "kind": "free_html",
        "order": 0,
        "html_i18n": {"es": html_es},
        "scoped_css": "",
    }


def test_validator_accepts_canonical_youtube_embed() -> None:
    report = validate_free_blocks_deterministic(
        site_id="demo-site",
        blocks=[_free_block(f"<section>{CANONICAL_EMBED}</section>")],
        valid_asset_ids=set(),
    )
    assert report.passed, [v.rule for v in report.violations]


def test_validator_flags_non_allowlisted_iframe() -> None:
    evil = '<iframe src="https://www.youtube.com/embed/ZvbDVAlta4M" title="x"></iframe>'
    report = validate_free_blocks_deterministic(
        site_id="demo-site",
        blocks=[_free_block(f"<section>{evil}</section>")],
        valid_asset_ids=set(),
    )
    assert not report.passed
    assert any(v.rule == "forbidden_iframe_tag" for v in report.violations)
