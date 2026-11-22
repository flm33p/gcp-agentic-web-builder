"""Export deterministic OpenAPI 3.1.0 contract for Dart (Flutter) and TypeScript (Astro)."""

from __future__ import annotations

import json
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = BACKEND_DIR.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.main import app  # noqa: E402


def export_openapi_contracts() -> list[Path]:
    """Generate openapi.json deterministically in both backend/ and repository root."""
    schema = app.openapi()
    serialized = json.dumps(schema, indent=2, sort_keys=True, ensure_ascii=False) + "\n"
    targets = [
        BACKEND_DIR / "openapi.json",
        REPO_ROOT / "openapi.json",
    ]
    for target in targets:
        target.write_text(serialized, encoding="utf-8")
    return targets


if __name__ == "__main__":
    written = export_openapi_contracts()
    for path in written:
        print(f"Exported OpenAPI 3.1 schema to {path}")
