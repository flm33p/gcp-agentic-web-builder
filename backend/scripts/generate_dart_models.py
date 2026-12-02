"""Generate deterministic Dart 3 models from backend/openapi.json (OpenAPI 3.1.0).

Produces `admin_panel/lib/data/models/openapi_models.dart` with 1:1 parity against
all FastAPI / Pydantic v2 schemas and enums. Designed to emit byte-for-byte
identical output to `admin_panel/tool/generate_openapi_models.dart`.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

BACKEND_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = BACKEND_DIR.parent
DEFAULT_OPENAPI_PATH = BACKEND_DIR / "openapi.json"
DEFAULT_OUTPUT_PATH = REPO_ROOT / "admin_panel" / "lib" / "data" / "models" / "openapi_models.dart"

INLINE_ENUM_NAMES: dict[tuple[str, str], tuple[str, str]] = {
    (
        "CollectionFieldSpec",
        "field_type",
    ): ("CollectionFieldType", "Supported field types for dynamic Firestore collections."),
    (
        "RagIndexConfig",
        "distance_measure",
    ): ("RagDistanceMeasure", "Vector distance metrics supported by Firestore Vector Search."),
}

LIST_FACTORY_DEFAULTS: dict[tuple[str, str], tuple[str, str]] = {
    ("AdminSettingsPayload", "enabled_decision_providers"): (
        "const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback]",
        "const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback]",
    ),
    ("AdminSettingsPayload", "enabled_generative_providers"): (
        "const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible]",
        "const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible]",
    ),
    ("AdminSettingsPayload", "enabled_themes"): (
        "const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist, StyleTheme.obsidian, StyleTheme.editorial, StyleTheme.swiss, StyleTheme.nordic, StyleTheme.showcase]",
        "const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist, StyleTheme.obsidian, StyleTheme.editorial, StyleTheme.swiss, StyleTheme.nordic, StyleTheme.showcase]",
    ),
    ("CatalogSectionConfig", "translatable_fields"): (
        "const <CatalogGeneratableField>[CatalogGeneratableField.category, CatalogGeneratableField.summary, CatalogGeneratableField.description]",
        "const <CatalogGeneratableField>[CatalogGeneratableField.category, CatalogGeneratableField.summary, CatalogGeneratableField.description]",
    ),
    ("DecisionEvaluationRequest", "fallback_providers"): (
        "const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback]",
        "const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback]",
    ),
    ("DiscoveredModelInfo", "supported_efforts"): (
        "const <ReasoningEffort>[]",
        "const <ReasoningEffort>[]",
    ),
    ("GenerativeSynthesisRequest", "fallback_providers"): (
        "const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal]",
        "const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal]",
    ),
    ("PlanSiteRequest", "supported_locales"): (
        "const <LocaleCode>[LocaleCode.es, LocaleCode.en]",
        "const <LocaleCode>[LocaleCode.es, LocaleCode.en]",
    ),
    ("SandboxIframeConfig", "sandbox_attributes"): (
        "const <String>['allow-scripts']",
        "const <String>['allow-scripts']",
    ),
    ("SiteBlueprint", "supported_locales"): (
        "const <LocaleCode>[LocaleCode.es, LocaleCode.en]",
        "const <LocaleCode>[LocaleCode.es, LocaleCode.en]",
    ),
    ("SiteSpec", "supported_locales"): (
        "const <LocaleCode>[LocaleCode.es, LocaleCode.en]",
        "const <LocaleCode>[LocaleCode.es, LocaleCode.en]",
    ),
}


@dataclass(frozen=True)
class FieldInfo:
    """Resolved Dart metadata for a single OpenAPI object property."""

    json_key: str
    dart_name: str
    dart_type: str
    base_type: str
    nullable: bool
    required_param: bool
    default_expr: str | None
    from_json_expr: str
    to_json_expr: str


def snake_to_camel(raw: str) -> str:
    """Convert snake_case, kebab-case, or SCREAMING_SNAKE_CASE into Dart lowerCamelCase."""
    parts = [part for part in re.split(r"[_-]+", raw) if part]
    if not parts:
        return raw
    first = parts[0].lower()
    rest = [part[:1].upper() + part[1:].lower() for part in parts[1:]]
    result = first + "".join(rest)
    if result and result[0].isdigit():
        return f"v{result}"
    return result


def escape_dart_string(value: str) -> str:
    """Escape a Python string as a single-quoted Dart string literal."""
    escaped = (
        value.replace("\\", "\\\\")
        .replace("'", "\\'")
        .replace("$", "\\$")
        .replace("\n", "\\n")
        .replace("\r", "\\r")
    )
    return f"'{escaped}'"


def _unwrap_nullable(prop_schema: dict[str, Any]) -> tuple[dict[str, Any], bool]:
    if "anyOf" not in prop_schema:
        return prop_schema, False
    variants = prop_schema["anyOf"]
    has_null = any(v.get("type") == "null" for v in variants)
    non_null = [v for v in variants if v.get("type") != "null"]
    if has_null and len(non_null) == 1:
        merged = dict(non_null[0])
        if "default" in prop_schema and "default" not in merged:
            merged["default"] = prop_schema["default"]
        return merged, True
    return prop_schema, has_null


def _ref_name(ref: str) -> str:
    return ref.rsplit("/", 1)[-1]


def _resolve_field(
    schema_name: str,
    prop_key: str,
    prop_schema: dict[str, Any],
    is_required: bool,
    all_schemas: dict[str, Any],
    enum_names: set[str],
) -> FieldInfo:
    dart_name = snake_to_camel(prop_key)
    unwrapped, has_null = _unwrap_nullable(prop_schema)
    has_explicit_default = "default" in prop_schema or "default" in unwrapped

    # Check inline synthetic enum first
    if (schema_name, prop_key) in INLINE_ENUM_NAMES:
        enum_type, _ = INLINE_ENUM_NAMES[(schema_name, prop_key)]
        default_raw = prop_schema.get("default", unwrapped.get("default"))
        default_expr = (
            f"{enum_type}.{snake_to_camel(str(default_raw))}"
            if default_raw is not None
            else None
        )
        nullable = has_null and not is_required and default_expr is None
        req_param = is_required and default_expr is None
        if nullable:
            from_expr = (
                f"json['{prop_key}'] == null ? null : "
                f"{enum_type}.fromJson(json['{prop_key}'] as String)"
            )
            to_expr = f"if ({dart_name} case final v?) '{prop_key}': v.toJson(),"
        elif default_expr is not None:
            from_expr = (
                f"json['{prop_key}'] == null ? {default_expr} : "
                f"{enum_type}.fromJson(json['{prop_key}'] as String)"
            )
            to_expr = f"'{prop_key}': {dart_name}.toJson(),"
        else:
            from_expr = f"{enum_type}.fromJson(json['{prop_key}'] as String)"
            to_expr = f"'{prop_key}': {dart_name}.toJson(),"
        return FieldInfo(
            json_key=prop_key,
            dart_name=dart_name,
            dart_type=f"{enum_type}?" if nullable else enum_type,
            base_type=enum_type,
            nullable=nullable,
            required_param=req_param,
            default_expr=default_expr,
            from_json_expr=from_expr,
            to_json_expr=to_expr,
        )

    # Heterogeneous union without null (e.g., primary_provider: DecisionProvider | GenerativeProvider | "firestore_native")
    if "anyOf" in unwrapped and not has_null:
        return FieldInfo(
            json_key=prop_key,
            dart_name=dart_name,
            dart_type="String",
            base_type="String",
            nullable=False,
            required_param=is_required,
            default_expr=None,
            from_json_expr=f"json['{prop_key}'] as String",
            to_json_expr=f"'{prop_key}': {dart_name},",
        )

    # $ref to another schema or enum
    if "$ref" in unwrapped:
        target = _ref_name(unwrapped["$ref"])
        is_enum = target in enum_names
        default_raw = prop_schema.get("default", unwrapped.get("default"))
        if is_enum:
            default_expr = (
                f"{target}.{snake_to_camel(str(default_raw))}"
                if default_raw is not None
                else None
            )
            nullable = has_null or (not is_required and default_expr is None)
            req_param = is_required and default_expr is None
            if nullable:
                from_expr = (
                    f"json['{prop_key}'] == null ? null : "
                    f"{target}.fromJson(json['{prop_key}'] as String)"
                )
                to_expr = f"if ({dart_name} case final v?) '{prop_key}': v.toJson(),"
            elif default_expr is not None:
                from_expr = (
                    f"json['{prop_key}'] == null ? {default_expr} : "
                    f"{target}.fromJson(json['{prop_key}'] as String)"
                )
                to_expr = f"'{prop_key}': {dart_name}.toJson(),"
            else:
                from_expr = f"{target}.fromJson(json['{prop_key}'] as String)"
                to_expr = f"'{prop_key}': {dart_name}.toJson(),"
            return FieldInfo(
                json_key=prop_key,
                dart_name=dart_name,
                dart_type=f"{target}?" if nullable else target,
                base_type=target,
                nullable=nullable,
                required_param=req_param,
                default_expr=default_expr,
                from_json_expr=from_expr,
                to_json_expr=to_expr,
            )

        # Nested object $ref
        target_schema = all_schemas.get(target, {})
        target_req = target_schema.get("required", [])
        can_const_default = (not is_required) and (not has_null) and (len(target_req) == 0)
        default_expr = f"const {target}()" if can_const_default else None
        nullable = has_null or (not is_required and default_expr is None)
        req_param = is_required and default_expr is None
        if nullable:
            from_expr = (
                f"json['{prop_key}'] == null ? null : "
                f"{target}.fromJson(Map<String, dynamic>.from(json['{prop_key}'] as Map<dynamic, dynamic>))"
            )
            to_expr = f"if ({dart_name} case final v?) '{prop_key}': v.toJson(),"
        elif default_expr is not None:
            from_expr = (
                f"json['{prop_key}'] == null ? {default_expr} : "
                f"{target}.fromJson(Map<String, dynamic>.from(json['{prop_key}'] as Map<dynamic, dynamic>))"
            )
            to_expr = f"'{prop_key}': {dart_name}.toJson(),"
        else:
            from_expr = (
                f"{target}.fromJson(Map<String, dynamic>.from(json['{prop_key}'] as Map<dynamic, dynamic>))"
            )
            to_expr = f"'{prop_key}': {dart_name}.toJson(),"
        return FieldInfo(
            json_key=prop_key,
            dart_name=dart_name,
            dart_type=f"{target}?" if nullable else target,
            base_type=target,
            nullable=nullable,
            required_param=req_param,
            default_expr=default_expr,
            from_json_expr=from_expr,
            to_json_expr=to_expr,
        )

    schema_type = unwrapped.get("type")

    # Array fields
    if schema_type == "array":
        items = unwrapped.get("items", {})
        if "$ref" in items:
            item_type = _ref_name(items["$ref"])
            is_item_enum = item_type in enum_names
            map_expr = (
                f"(dynamic e) => {item_type}.fromJson(e as String)"
                if is_item_enum
                else f"(dynamic e) => {item_type}.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))"
            )
            to_map_expr = f"({item_type} e) => e.toJson()"
        elif items.get("type") == "string":
            item_type = "String"
            map_expr = "(dynamic e) => e as String"
            to_map_expr = None
        elif items.get("type") == "array" and items.get("items", {}).get("type") == "number":
            item_type = "List<double>"
            map_expr = (
                "(dynamic row) => (row as List<dynamic>).map<double>((dynamic v) => (v as num).toDouble()).toList()"
            )
            to_map_expr = None
        elif items.get("type") == "object":
            item_type = "Map<String, dynamic>"
            map_expr = "(dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)"
            to_map_expr = None
        elif "anyOf" in items:
            item_type = "Object"
            map_expr = "(dynamic e) => e as Object"
            to_map_expr = None
        else:
            item_type = "dynamic"
            map_expr = "(dynamic e) => e"
            to_map_expr = None

        list_type = f"List<{item_type}>"
        if (schema_name, prop_key) in LIST_FACTORY_DEFAULTS:
            default_expr, fallback_expr = LIST_FACTORY_DEFAULTS[(schema_name, prop_key)]
        elif not is_required and not has_null:
            default_expr = f"const <{item_type}>[]"
            fallback_expr = default_expr
        else:
            default_expr = None
            fallback_expr = None

        nullable = has_null
        req_param = is_required and default_expr is None
        decode_list = f"(json['{prop_key}'] as List<dynamic>).map<{item_type}>({map_expr}).toList()"

        if nullable:
            from_expr = f"json['{prop_key}'] == null ? null : {decode_list}"
            if to_map_expr is not None:
                to_expr = (
                    f"if ({dart_name} case final v?) '{prop_key}': v.map({to_map_expr}).toList(),"
                )
            else:
                to_expr = f"if ({dart_name} case final v?) '{prop_key}': v,"
        elif fallback_expr is not None:
            from_expr = f"json['{prop_key}'] == null ? {fallback_expr} : {decode_list}"
            if to_map_expr is not None:
                to_expr = f"'{prop_key}': {dart_name}.map({to_map_expr}).toList(),"
            else:
                to_expr = f"'{prop_key}': {dart_name},"
        else:
            from_expr = decode_list
            if to_map_expr is not None:
                to_expr = f"'{prop_key}': {dart_name}.map({to_map_expr}).toList(),"
            else:
                to_expr = f"'{prop_key}': {dart_name},"

        return FieldInfo(
            json_key=prop_key,
            dart_name=dart_name,
            dart_type=f"{list_type}?" if nullable else list_type,
            base_type=list_type,
            nullable=nullable,
            required_param=req_param,
            default_expr=default_expr,
            from_json_expr=from_expr,
            to_json_expr=to_expr,
        )

    # Object / Map fields
    if schema_type == "object":
        add_props = unwrapped.get("additionalProperties")
        if isinstance(add_props, dict) and "$ref" in add_props:
            val_type = _ref_name(add_props["$ref"])
            map_type = f"Map<String, {val_type}>"
            decode_map = (
                f"(json['{prop_key}'] as Map<dynamic, dynamic>).map<String, {val_type}>("
                f"(dynamic k, dynamic v) => MapEntry<String, {val_type}>(k as String, "
                f"{val_type}.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>))))"
            )
            encode_val = (
                f"{dart_name}.map<String, dynamic>((String k, {val_type} v) => "
                "MapEntry<String, dynamic>(k, v.toJson()))"
            )
            encode_nullable_val = (
                f"v.map<String, dynamic>((String k, {val_type} item) => "
                "MapEntry<String, dynamic>(k, item.toJson()))"
            )
        elif isinstance(add_props, dict) and add_props.get("type") == "string":
            map_type = "Map<String, String>"
            decode_map = (
                f"(json['{prop_key}'] as Map<dynamic, dynamic>).map<String, String>("
                "(dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String))"
            )
            encode_val = dart_name
            encode_nullable_val = "v"
        elif (
            isinstance(add_props, dict)
            and add_props.get("type") == "object"
            and isinstance(add_props.get("additionalProperties"), dict)
            and add_props["additionalProperties"].get("type") == "string"
        ):
            map_type = "Map<String, Map<String, String>>"
            decode_map = (
                f"(json['{prop_key}'] as Map<dynamic, dynamic>).map<String, Map<String, String>>("
                "(dynamic k, dynamic v) => MapEntry<String, Map<String, String>>("
                "k as String, (v as Map<dynamic, dynamic>).map<String, String>("
                "(dynamic ik, dynamic iv) => MapEntry<String, String>(ik as String, iv as String))))"
            )
            encode_val = dart_name
            encode_nullable_val = "v"
        else:
            map_type = "Map<String, dynamic>"
            decode_map = f"Map<String, dynamic>.from(json['{prop_key}'] as Map<dynamic, dynamic>)"
            encode_val = dart_name
            encode_nullable_val = "v"

        # ValidationError.ctx is {type: object} optional without additionalProperties
        is_optional_plain_object = (not is_required) and (add_props is None)
        nullable = has_null or is_optional_plain_object
        default_expr = (
            None
            if (is_required or nullable)
            else f"const {map_type.replace('Map<', '<', 1)}{{}}"
        )
        req_param = is_required and default_expr is None

        if nullable:
            from_expr = f"json['{prop_key}'] == null ? null : {decode_map}"
            to_expr = f"if ({dart_name} case final v?) '{prop_key}': {encode_nullable_val},"
        elif default_expr is not None:
            from_expr = f"json['{prop_key}'] == null ? {default_expr} : {decode_map}"
            to_expr = f"'{prop_key}': {encode_val},"
        else:
            from_expr = decode_map
            to_expr = f"'{prop_key}': {encode_val},"

        return FieldInfo(
            json_key=prop_key,
            dart_name=dart_name,
            dart_type=f"{map_type}?" if nullable else map_type,
            base_type=map_type,
            nullable=nullable,
            required_param=req_param,
            default_expr=default_expr,
            from_json_expr=from_expr,
            to_json_expr=to_expr,
        )

    # DateTime strings
    if schema_type == "string" and unwrapped.get("format") == "date-time":
        nullable = has_null or not is_required
        req_param = is_required
        if nullable:
            from_expr = (
                f"json['{prop_key}'] == null ? null : "
                f"DateTime.parse(json['{prop_key}'] as String)"
            )
            to_expr = (
                f"if ({dart_name} case final v?) '{prop_key}': v.toUtc().toIso8601String(),"
            )
        else:
            from_expr = f"DateTime.parse(json['{prop_key}'] as String)"
            to_expr = f"'{prop_key}': {dart_name}.toUtc().toIso8601String(),"
        return FieldInfo(
            json_key=prop_key,
            dart_name=dart_name,
            dart_type="DateTime?" if nullable else "DateTime",
            base_type="DateTime",
            nullable=nullable,
            required_param=req_param,
            default_expr=None,
            from_json_expr=from_expr,
            to_json_expr=to_expr,
        )

    # Scalar primitives
    raw_default = prop_schema.get("default", unwrapped.get("default"))
    if schema_type == "string":
        base_type = "String"
        default_expr = escape_dart_string(str(raw_default)) if raw_default is not None else None
        nullable = has_null or (not is_required and default_expr is None)
        req_param = is_required and default_expr is None
        if nullable:
            from_expr = f"json['{prop_key}'] as String?"
            to_expr = f"if ({dart_name} case final v?) '{prop_key}': v,"
        elif default_expr is not None:
            from_expr = f"json['{prop_key}'] as String? ?? {default_expr}"
            to_expr = f"'{prop_key}': {dart_name},"
        else:
            from_expr = f"json['{prop_key}'] as String"
            to_expr = f"'{prop_key}': {dart_name},"
    elif schema_type == "integer":
        base_type = "int"
        default_expr = str(int(raw_default)) if raw_default is not None else None
        nullable = has_null or (not is_required and default_expr is None)
        req_param = is_required and default_expr is None
        if nullable:
            from_expr = f"(json['{prop_key}'] as num?)?.toInt()"
            to_expr = f"if ({dart_name} case final v?) '{prop_key}': v,"
        elif default_expr is not None:
            from_expr = f"(json['{prop_key}'] as num?)?.toInt() ?? {default_expr}"
            to_expr = f"'{prop_key}': {dart_name},"
        else:
            from_expr = f"(json['{prop_key}'] as num).toInt()"
            to_expr = f"'{prop_key}': {dart_name},"
    elif schema_type == "number":
        base_type = "double"
        default_expr = str(float(raw_default)) if raw_default is not None else None
        nullable = has_null or (not is_required and default_expr is None)
        req_param = is_required and default_expr is None
        if nullable:
            from_expr = f"(json['{prop_key}'] as num?)?.toDouble()"
            to_expr = f"if ({dart_name} case final v?) '{prop_key}': v,"
        elif default_expr is not None:
            from_expr = f"(json['{prop_key}'] as num?)?.toDouble() ?? {default_expr}"
            to_expr = f"'{prop_key}': {dart_name},"
        else:
            from_expr = f"(json['{prop_key}'] as num).toDouble()"
            to_expr = f"'{prop_key}': {dart_name},"
    elif schema_type == "boolean":
        base_type = "bool"
        if raw_default is not None:
            default_expr = "true" if bool(raw_default) else "false"
        else:
            default_expr = None
        nullable = has_null or (not is_required and default_expr is None)
        req_param = is_required and default_expr is None
        if nullable:
            from_expr = f"json['{prop_key}'] as bool?"
            to_expr = f"if ({dart_name} case final v?) '{prop_key}': v,"
        elif default_expr is not None:
            from_expr = f"json['{prop_key}'] as bool? ?? {default_expr}"
            to_expr = f"'{prop_key}': {dart_name},"
        else:
            from_expr = f"json['{prop_key}'] as bool"
            to_expr = f"'{prop_key}': {dart_name},"
    else:
        # Untyped optional field (e.g. ValidationError.input)
        base_type = "Object"
        default_expr = None
        nullable = True
        req_param = False
        from_expr = f"json['{prop_key}']"
        to_expr = f"if ({dart_name} case final v?) '{prop_key}': v,"

    return FieldInfo(
        json_key=prop_key,
        dart_name=dart_name,
        dart_type=f"{base_type}?" if (nullable and not has_explicit_default) or (has_null and default_expr is None) else base_type,
        base_type=base_type,
        nullable=nullable,
        required_param=req_param,
        default_expr=default_expr,
        from_json_expr=from_expr,
        to_json_expr=to_expr,
    )


def _render_enum(name: str, values: list[str], description: str) -> list[str]:
    lines: list[str] = []
    if description:
        lines.append(f"/// {description}")
    lines.append(f"enum {name} {{")
    for idx, val in enumerate(values):
        member = snake_to_camel(val)
        sep = ";" if idx == len(values) - 1 else ","
        lines.append(f"  {member}({escape_dart_string(val)}){sep}")
    lines.append("")
    lines.append(f"  const {name}(this.value);")
    lines.append("  final String value;")
    lines.append("")
    lines.append("  String toJson() => value;")
    lines.append("")
    lines.append(f"  static {name} fromJson(String raw) {{")
    lines.append(f"    for (final {name} item in values) {{")
    lines.append("      if (item.value == raw) {")
    lines.append("        return item;")
    lines.append("      }")
    lines.append("    }")
    lines.append(
        f"    throw ArgumentError.value(raw, '{name}', 'Unknown {name} value: $raw');"
    )
    lines.append("  }")
    lines.append("}")
    return lines


def _render_class(
    name: str,
    schema: dict[str, Any],
    all_schemas: dict[str, Any],
    enum_names: set[str],
) -> list[str]:
    props: dict[str, Any] = schema.get("properties", {})
    required_keys = set(schema.get("required", []))
    fields = [
        _resolve_field(
            name,
            prop_key,
            props[prop_key],
            prop_key in required_keys,
            all_schemas,
            enum_names,
        )
        for prop_key in sorted(props.keys())
    ]

    lines: list[str] = []
    desc = str(schema.get("description", "")).strip()
    if desc:
        lines.append(f"/// {desc}")
    lines.append(f"class {name} {{")
    if not fields:
        lines.append(f"  const {name}();")
    else:
        lines.append(f"  const {name}({{")
        for f in fields:
            if f.required_param:
                lines.append(f"    required this.{f.dart_name},")
            elif f.default_expr is not None:
                lines.append(f"    this.{f.dart_name} = {f.default_expr},")
            else:
                lines.append(f"    this.{f.dart_name},")
        lines.append("  });")
        lines.append("")
        for f in fields:
            lines.append(f"  final {f.dart_type} {f.dart_name};")

    lines.append("")
    lines.append(f"  factory {name}.fromJson(Map<String, dynamic> json) {{")
    lines.append(f"    return {name}(")
    for f in fields:
        lines.append(f"      {f.dart_name}: {f.from_json_expr},")
    lines.append("    );")
    lines.append("  }")

    lines.append("")
    lines.append("  Map<String, dynamic> toJson() {")
    lines.append("    return <String, dynamic>{")
    for f in fields:
        lines.append(f"      {f.to_json_expr}")
    lines.append("    };")
    lines.append("  }")

    if fields:
        lines.append("")
        lines.append(f"  {name} copyWith({{")
        for f in fields:
            if f.nullable:
                lines.append(f"    Object? {f.dart_name} = _unset,")
            else:
                lines.append(f"    {f.base_type}? {f.dart_name},")
        lines.append("  }) {")
        lines.append(f"    return {name}(")
        for f in fields:
            if f.nullable:
                cast_expr = (
                    f.dart_name
                    if f.dart_type == "Object?"
                    else f"{f.dart_name} as {f.dart_type}"
                )
                lines.append(
                    f"      {f.dart_name}: identical({f.dart_name}, _unset) "
                    f"? this.{f.dart_name} : {cast_expr},"
                )
            else:
                lines.append(
                    f"      {f.dart_name}: {f.dart_name} ?? this.{f.dart_name},"
                )
        lines.append("    );")
        lines.append("  }")

    lines.append("}")
    return lines


def generate_dart_source(openapi_schema: dict[str, Any]) -> str:
    """Render deterministic Dart source code from an OpenAPI 3.1.0 dictionary."""
    schemas: dict[str, Any] = openapi_schema["components"]["schemas"]

    enum_defs: dict[str, tuple[list[str], str]] = {}
    object_schemas: dict[str, dict[str, Any]] = {}
    for name, schema in schemas.items():
        if "enum" in schema:
            enum_defs[name] = (
                [str(v) for v in schema["enum"]],
                str(schema.get("description", "")).strip(),
            )
        else:
            object_schemas[name] = schema
            for prop_key, prop_schema in schema.get("properties", {}).items():
                if (name, prop_key) in INLINE_ENUM_NAMES and "enum" in prop_schema:
                    synth_name, synth_desc = INLINE_ENUM_NAMES[(name, prop_key)]
                    enum_defs[synth_name] = (
                        [str(v) for v in prop_schema["enum"]],
                        synth_desc,
                    )

    enum_names = set(enum_defs.keys())

    out: list[str] = [
        "// GENERATED CODE - DO NOT MODIFY BY HAND.",
        "// Generated deterministically from backend/openapi.json (OpenAPI "
        f"{openapi_schema.get('openapi', '3.1.0')}).",
        "//",
        "// Keep 1:1 parity with FastAPI / Pydantic v2 schemas via:",
        "//   python backend/scripts/generate_dart_models.py",
        "//   dart run tool/generate_openapi_models.dart",
        "",
        "const Object _unset = Object();",
        "",
    ]

    for enum_name in sorted(enum_defs.keys()):
        values, desc = enum_defs[enum_name]
        out.extend(_render_enum(enum_name, values, desc))
        out.append("")

    # Domain helpers matching backend/app/schemas/inference.py
    out.extend(
        [
            "/// Supported values for `InferenceBinding.primaryProvider`.",
            "abstract final class PrimaryProviderConstants {",
            "  static const String firestoreNative = 'firestore_native';",
            "",
            "  static final List<String> decisionProviders = <String>[",
            "    for (final DecisionProvider p in DecisionProvider.values) p.value,",
            "  ];",
            "",
            "  static final List<String> generativeProviders = <String>[",
            "    for (final GenerativeProvider p in GenerativeProvider.values) p.value,",
            "  ];",
            "",
            "  static final List<String> allValues = <String>[",
            "    firestoreNative,",
            "    ...decisionProviders,",
            "    ...generativeProviders,",
            "  ];",
            "}",
            "",
            "/// Returns true when [modelName] or [modelTier] resolves to argon/carbon.",
            "bool isArgonOrCarbonModel({",
            "  String? modelName,",
            "  ModelTier modelTier = ModelTier.low,",
            "}) {",
            "  if (modelName != null && modelName.trim().isNotEmpty) {",
            "    final String lower = modelName.toLowerCase();",
            "    return lower.contains('argon') || lower.contains('carbon');",
            "  }",
            "  return modelTier == ModelTier.mid || modelTier == ModelTier.high;",
            "}",
            "",
            "/// Returns supported [ReasoningEffort] levels for a given model/tier/endpoint.",
            "List<ReasoningEffort> allowedEffortsForModel({",
            "  String? modelName,",
            "  ModelTier modelTier = ModelTier.low,",
            "  String? provider,",
            "}) {",
            "  final String lower = (modelName ?? '').trim().toLowerCase();",
            "  final String providerLower = (provider ?? '').trim().toLowerCase();",
            "  if (lower.contains('gemini-decision') ||",
            "      lower.contains('clef') ||",
            "      lower.contains('jev-decision') ||",
            "      lower.contains('calibrated-rubric') ||",
            "      providerLower == 'gemini_decisions' ||",
            "      providerLower == 'cloudflare_clef' ||",
            "      providerLower == 'jev_api' ||",
            "      providerLower == 'calibrated_fallback') {",
            "    return const <ReasoningEffort>[];",
            "  }",
            "  if (lower.isEmpty) {",
            "    return const <ReasoningEffort>[];",
            "  }",
            "  if (lower.contains('argon') || lower.contains('carbon')) {",
            "    return const <ReasoningEffort>[",
            "      ReasoningEffort.low,",
            "      ReasoningEffort.medium,",
            "      ReasoningEffort.high,",
            "    ];",
            "  }",
            "  if (lower.contains('hydrogen') ||",
            "      ((providerLower.isEmpty ||",
            "              providerLower == 'gemini_ai_studio' ||",
            "              providerLower == 'vertex_ai') &&",
            "          (lower.contains('gemini-2.5') ||",
            "              lower.contains('gemini-3') ||",
            "              lower.contains('gemini-4') ||",
            "              lower.contains('flash-thinking') ||",
            "              lower.contains('thinking')))) {",
            "    return const <ReasoningEffort>[",
            "      ReasoningEffort.minimal,",
            "      ReasoningEffort.low,",
            "      ReasoningEffort.medium,",
            "      ReasoningEffort.high,",
            "      ReasoningEffort.xhigh,",
            "    ];",
            "  }",
            "  if (providerLower == 'ollama_local' || lower.contains(':')) {",
            "    if (lower.contains('qwen3') ||",
            "        lower.contains('deepseek-r1') ||",
            "        lower.contains('qwq') ||",
            "        lower.contains('gpt-oss') ||",
            "        lower.contains('thinking')) {",
            "      return const <ReasoningEffort>[",
            "        ReasoningEffort.minimal,",
            "        ReasoningEffort.low,",
            "        ReasoningEffort.medium,",
            "        ReasoningEffort.high,",
            "      ];",
            "    }",
            "    return const <ReasoningEffort>[];",
            "  }",
            "  if (providerLower.isEmpty || providerLower == 'byok_openai_compatible') {",
            "    if (lower.contains('qwen3') || lower.contains('thinking')) {",
            "      return const <ReasoningEffort>[",
            "        ReasoningEffort.minimal,",
            "        ReasoningEffort.low,",
            "        ReasoningEffort.medium,",
            "        ReasoningEffort.high,",
            "      ];",
            "    }",
            "    if (lower.contains('o1') ||",
            "        lower.contains('o3') ||",
            "        lower.contains('o4') ||",
            "        lower.contains('deepseek-r1') ||",
            "        lower.contains('qwq')) {",
            "      return const <ReasoningEffort>[",
            "        ReasoningEffort.low,",
            "        ReasoningEffort.medium,",
            "        ReasoningEffort.high,",
            "      ];",
            "    }",
            "    if (lower.contains('gpt-5') || lower.contains('gpt-6')) {",
            "      return const <ReasoningEffort>[",
            "        ReasoningEffort.minimal,",
            "        ReasoningEffort.low,",
            "        ReasoningEffort.medium,",
            "        ReasoningEffort.high,",
            "        ReasoningEffort.xhigh,",
            "      ];",
            "    }",
            "  }",
            "  return const <ReasoningEffort>[];",
            "}",
            "",
            "/// Validates that [reasoningEffort] is supported by [modelName] / [modelTier].",
            "/// Mirrors `validate_model_and_effort` in `backend/app/schemas/inference.py`.",
            "void validateModelAndEffort({",
            "  String? modelName,",
            "  required ModelTier modelTier,",
            "  ReasoningEffort? reasoningEffort,",
            "  String? provider,",
            "}) {",
            "  if (reasoningEffort == null) {",
            "    return;",
            "  }",
            "  final String cleanModel = (modelName ?? '').trim();",
            "  final String providerLower = (provider ?? '').trim().toLowerCase();",
            "  final List<ReasoningEffort> allowed;",
            "  final String target;",
            "  final bool argonOrCarbon;",
            "  if (cleanModel.isNotEmpty) {",
            "    allowed = allowedEffortsForModel(",
            "      modelName: cleanModel,",
            "      modelTier: modelTier,",
            "      provider: provider,",
            "    );",
            "    target = cleanModel;",
            "    final String lower = cleanModel.toLowerCase();",
            "    argonOrCarbon = lower.contains('argon') || lower.contains('carbon');",
            "  } else {",
            "    if (providerLower == 'gemini_decisions' ||",
            "        providerLower == 'cloudflare_clef' ||",
            "        providerLower == 'jev_api' ||",
            "        providerLower == 'calibrated_fallback') {",
            "      allowed = const <ReasoningEffort>[];",
            "    } else if (modelTier == ModelTier.mid || modelTier == ModelTier.high) {",
            "      allowed = const <ReasoningEffort>[",
            "        ReasoningEffort.low,",
            "        ReasoningEffort.medium,",
            "        ReasoningEffort.high,",
            "      ];",
            "    } else {",
            "      allowed = const <ReasoningEffort>[",
            "        ReasoningEffort.minimal,",
            "        ReasoningEffort.low,",
            "        ReasoningEffort.medium,",
            "        ReasoningEffort.high,",
            "        ReasoningEffort.xhigh,",
            "      ];",
            "    }",
            "    target = 'tier:${modelTier.value}';",
            "    argonOrCarbon = modelTier == ModelTier.mid || modelTier == ModelTier.high;",
            "  }",
            "  if (!allowed.contains(reasoningEffort)) {",
            "    if (argonOrCarbon) {",
            "      throw ArgumentError.value(",
            "        reasoningEffort.value,",
            "        'reasoningEffort',",
            "        \"Reasoning effort '${reasoningEffort.value}' is only supported on \"",
            "            \"hydrogen (low tier), not on '$target'.\",",
            "      );",
            "    }",
            "    throw ArgumentError.value(",
            "      reasoningEffort.value,",
            "      'reasoningEffort',",
            "      \"Reasoning effort '${reasoningEffort.value}' is not supported on '$target'.\",",
            "    );",
            "  }",
            "}",
            "",
        ]
    )

    for class_name in sorted(object_schemas.keys()):
        out.extend(
            _render_class(class_name, object_schemas[class_name], schemas, enum_names)
        )
        out.append("")

    return "\n".join(out)


def write_dart_models(
    openapi_path: Path = DEFAULT_OPENAPI_PATH,
    output_path: Path = DEFAULT_OUTPUT_PATH,
) -> Path:
    """Read OpenAPI JSON and write generated Dart models file deterministically."""
    openapi_data = json.loads(openapi_path.read_text(encoding="utf-8"))
    dart_source = generate_dart_source(openapi_data)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("w", encoding="utf-8", newline="\n") as fh:
        fh.write(dart_source)
    return output_path


if __name__ == "__main__":
    written = write_dart_models()
    print(f"Generated Dart OpenAPI models at {written}")
