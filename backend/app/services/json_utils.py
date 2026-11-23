"""Shared JSON extraction utilities for LLM structured responses."""

from __future__ import annotations

import json
import re
from typing import Any

_FENCED_JSON_RE = re.compile(r"```(?:json)?\s*([\s\S]*?)\s*```", re.IGNORECASE)


def extract_json_object(raw_text: str) -> dict[str, Any]:
    """Parse the first JSON object from an LLM response, stripping optional markdown fences."""
    text = (raw_text or "").strip()
    if not text:
        raise ValueError("Empty response from LLM.")

    candidates: list[str] = []
    fenced = _FENCED_JSON_RE.findall(text)
    if fenced:
        candidates.extend(block.strip() for block in fenced if block.strip())
    candidates.append(text)

    decoder = json.JSONDecoder()
    for candidate in candidates:
        try:
            loaded = json.loads(candidate)
            if isinstance(loaded, dict):
                return loaded
        except json.JSONDecodeError:
            pass

        idx = 0
        while idx < len(candidate):
            brace = candidate.find("{", idx)
            if brace == -1:
                break
            try:
                obj, _ = decoder.raw_decode(candidate, brace)
                if isinstance(obj, dict):
                    return obj
            except json.JSONDecodeError:
                pass
            idx = brace + 1

    raise ValueError("No valid JSON object found in LLM output.")
