// Deterministic Dart generator mirroring backend/scripts/generate_dart_models.py.
// Run from admin_panel/:
//   dart run tool/generate_openapi_models.dart

import 'dart:convert';
import 'dart:io';

const Map<String, (String, String)> _inlineEnumNames = <String, (String, String)>{
  'CollectionFieldSpec.field_type': (
    'CollectionFieldType',
    'Supported field types for dynamic Firestore collections.',
  ),
  'RagIndexConfig.distance_measure': (
    'RagDistanceMeasure',
    'Vector distance metrics supported by Firestore Vector Search.',
  ),
};

const Map<String, (String, String)> _listFactoryDefaults = <String, (String, String)>{
  'AdminSettingsPayload.enabled_decision_providers': (
    'const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback]',
    'const <DecisionProvider>[DecisionProvider.geminiDecisions, DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.ollamaLocal, DecisionProvider.calibratedFallback]',
  ),
  'AdminSettingsPayload.enabled_generative_providers': (
    'const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible]',
    'const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.vertexAi, GenerativeProvider.ollamaLocal, GenerativeProvider.byokOpenaiCompatible]',
  ),
  'AdminSettingsPayload.enabled_themes': (
    'const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist, StyleTheme.obsidian, StyleTheme.editorial, StyleTheme.swiss, StyleTheme.nordic, StyleTheme.showcase]',
    'const <StyleTheme>[StyleTheme.minimal, StyleTheme.terminal, StyleTheme.bento, StyleTheme.brutalist, StyleTheme.obsidian, StyleTheme.editorial, StyleTheme.swiss, StyleTheme.nordic, StyleTheme.showcase]',
  ),
  'CatalogSectionConfig.translatable_fields': (
    'const <CatalogGeneratableField>[CatalogGeneratableField.category, CatalogGeneratableField.summary, CatalogGeneratableField.description]',
    'const <CatalogGeneratableField>[CatalogGeneratableField.category, CatalogGeneratableField.summary, CatalogGeneratableField.description]',
  ),
  'DecisionEvaluationRequest.fallback_providers': (
    'const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback]',
    'const <DecisionProvider>[DecisionProvider.cloudflareClef, DecisionProvider.jevApi, DecisionProvider.calibratedFallback]',
  ),
  'DiscoveredModelInfo.supported_efforts': (
    'const <ReasoningEffort>[]',
    'const <ReasoningEffort>[]',
  ),
  'GenerativeSynthesisRequest.fallback_providers': (
    'const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal]',
    'const <GenerativeProvider>[GenerativeProvider.geminiAiStudio, GenerativeProvider.ollamaLocal]',
  ),
  'PlanSiteRequest.supported_locales': (
    'const <LocaleCode>[LocaleCode.es, LocaleCode.en]',
    'const <LocaleCode>[LocaleCode.es, LocaleCode.en]',
  ),
  'SandboxIframeConfig.sandbox_attributes': (
    "const <String>['allow-scripts']",
    "const <String>['allow-scripts']",
  ),
  'SiteBlueprint.supported_locales': (
    'const <LocaleCode>[LocaleCode.es, LocaleCode.en]',
    'const <LocaleCode>[LocaleCode.es, LocaleCode.en]',
  ),
  'SiteSpec.supported_locales': (
    'const <LocaleCode>[LocaleCode.es, LocaleCode.en]',
    'const <LocaleCode>[LocaleCode.es, LocaleCode.en]',
  ),
};

class _FieldInfo {
  const _FieldInfo({
    required this.jsonKey,
    required this.dartName,
    required this.dartType,
    required this.baseType,
    required this.nullable,
    required this.requiredParam,
    required this.defaultExpr,
    required this.fromJsonExpr,
    required this.toJsonExpr,
  });

  final String jsonKey;
  final String dartName;
  final String dartType;
  final String baseType;
  final bool nullable;
  final bool requiredParam;
  final String? defaultExpr;
  final String fromJsonExpr;
  final String toJsonExpr;
}

String snakeToCamel(String raw) {
  final List<String> parts =
      raw.split(RegExp(r'[_-]+')).where((String p) => p.isNotEmpty).toList();
  if (parts.isEmpty) {
    return raw;
  }
  final StringBuffer sb = StringBuffer(parts.first.toLowerCase());
  for (int i = 1; i < parts.length; i++) {
    final String part = parts[i];
    sb.write(part[0].toUpperCase());
    if (part.length > 1) {
      sb.write(part.substring(1).toLowerCase());
    }
  }
  final String result = sb.toString();
  if (result.isNotEmpty && RegExp(r'^[0-9]').hasMatch(result)) {
    return 'v$result';
  }
  return result;
}

String escapeDartString(String value) {
  final String escaped = value
      .replaceAll('\\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
  return "'$escaped'";
}

String _refName(String ref) => ref.split('/').last;

(Map<String, dynamic>, bool) _unwrapNullable(Map<String, dynamic> propSchema) {
  final Object? rawAnyOf = propSchema['anyOf'];
  if (rawAnyOf is! List<dynamic>) {
    return (propSchema, false);
  }
  final List<Map<String, dynamic>> variants = rawAnyOf
      .map<Map<String, dynamic>>((dynamic v) => Map<String, dynamic>.from(v as Map<dynamic, dynamic>))
      .toList();
  final bool hasNull = variants.any((Map<String, dynamic> v) => v['type'] == 'null');
  final List<Map<String, dynamic>> nonNull = variants
      .where((Map<String, dynamic> v) => v['type'] != 'null')
      .toList();
  if (hasNull && nonNull.length == 1) {
    final Map<String, dynamic> merged = Map<String, dynamic>.from(nonNull.first);
    if (propSchema.containsKey('default') && !merged.containsKey('default')) {
      merged['default'] = propSchema['default'];
    }
    return (merged, true);
  }
  return (propSchema, hasNull);
}

_FieldInfo _resolveField(
  String schemaName,
  String propKey,
  Map<String, dynamic> propSchema,
  bool isRequired,
  Map<String, dynamic> allSchemas,
  Set<String> enumNames,
) {
  final String dartName = snakeToCamel(propKey);
  final (Map<String, dynamic> unwrapped, bool hasNull) = _unwrapNullable(propSchema);
  final bool hasExplicitDefault =
      propSchema.containsKey('default') || unwrapped.containsKey('default');
  final String compoundKey = '$schemaName.$propKey';

  if (_inlineEnumNames.containsKey(compoundKey)) {
    final (String enumType, _) = _inlineEnumNames[compoundKey]!;
    final Object? defaultRaw = propSchema.containsKey('default')
        ? propSchema['default']
        : unwrapped['default'];
    final String? defaultExpr =
        defaultRaw != null ? '$enumType.${snakeToCamel(defaultRaw.toString())}' : null;
    final bool nullable = hasNull && !isRequired && defaultExpr == null;
    final bool reqParam = isRequired && defaultExpr == null;
    final String fromExpr = nullable
        ? "json['$propKey'] == null ? null : $enumType.fromJson(json['$propKey'] as String)"
        : (defaultExpr != null
            ? "json['$propKey'] == null ? $defaultExpr : $enumType.fromJson(json['$propKey'] as String)"
            : "$enumType.fromJson(json['$propKey'] as String)");
    final String toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': v.toJson(),"
        : "'$propKey': $dartName.toJson(),";
    return _FieldInfo(
      jsonKey: propKey,
      dartName: dartName,
      dartType: nullable ? '$enumType?' : enumType,
      baseType: enumType,
      nullable: nullable,
      requiredParam: reqParam,
      defaultExpr: defaultExpr,
      fromJsonExpr: fromExpr,
      toJsonExpr: toExpr,
    );
  }

  if (unwrapped.containsKey('anyOf') && !hasNull) {
    return _FieldInfo(
      jsonKey: propKey,
      dartName: dartName,
      dartType: 'String',
      baseType: 'String',
      nullable: false,
      requiredParam: isRequired,
      defaultExpr: null,
      fromJsonExpr: "json['$propKey'] as String",
      toJsonExpr: "'$propKey': $dartName,",
    );
  }

  if (unwrapped.containsKey(r'$ref')) {
    final String target = _refName(unwrapped[r'$ref'] as String);
    final bool isEnum = enumNames.contains(target);
    final Object? defaultRaw = propSchema.containsKey('default')
        ? propSchema['default']
        : unwrapped['default'];
    if (isEnum) {
      final String? defaultExpr =
          defaultRaw != null ? '$target.${snakeToCamel(defaultRaw.toString())}' : null;
      final bool nullable = hasNull || (!isRequired && defaultExpr == null);
      final bool reqParam = isRequired && defaultExpr == null;
      final String fromExpr = nullable
          ? "json['$propKey'] == null ? null : $target.fromJson(json['$propKey'] as String)"
          : (defaultExpr != null
              ? "json['$propKey'] == null ? $defaultExpr : $target.fromJson(json['$propKey'] as String)"
              : "$target.fromJson(json['$propKey'] as String)");
      final String toExpr = nullable
          ? "if ($dartName case final v?) '$propKey': v.toJson(),"
          : "'$propKey': $dartName.toJson(),";
      return _FieldInfo(
        jsonKey: propKey,
        dartName: dartName,
        dartType: nullable ? '$target?' : target,
        baseType: target,
        nullable: nullable,
        requiredParam: reqParam,
        defaultExpr: defaultExpr,
        fromJsonExpr: fromExpr,
        toJsonExpr: toExpr,
      );
    }

    final Map<String, dynamic> targetSchema = Map<String, dynamic>.from(
      (allSchemas[target] as Map<dynamic, dynamic>?) ?? <String, dynamic>{},
    );
    final List<dynamic> targetReq =
        (targetSchema['required'] as List<dynamic>?) ?? <dynamic>[];
    final bool canConstDefault = !isRequired && !hasNull && targetReq.isEmpty;
    final String? defaultExpr = canConstDefault ? 'const $target()' : null;
    final bool nullable = hasNull || (!isRequired && defaultExpr == null);
    final bool reqParam = isRequired && defaultExpr == null;
    final String decodeObj =
        "$target.fromJson(Map<String, dynamic>.from(json['$propKey'] as Map<dynamic, dynamic>))";
    final String fromExpr = nullable
        ? "json['$propKey'] == null ? null : $decodeObj"
        : (defaultExpr != null ? "json['$propKey'] == null ? $defaultExpr : $decodeObj" : decodeObj);
    final String toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': v.toJson(),"
        : "'$propKey': $dartName.toJson(),";
    return _FieldInfo(
      jsonKey: propKey,
      dartName: dartName,
      dartType: nullable ? '$target?' : target,
      baseType: target,
      nullable: nullable,
      requiredParam: reqParam,
      defaultExpr: defaultExpr,
      fromJsonExpr: fromExpr,
      toJsonExpr: toExpr,
    );
  }

  final String? schemaType = unwrapped['type'] as String?;

  if (schemaType == 'array') {
    final Map<String, dynamic> items = Map<String, dynamic>.from(
      (unwrapped['items'] as Map<dynamic, dynamic>?) ?? <String, dynamic>{},
    );
    String itemType;
    String mapExpr;
    String? toMapExpr;
    if (items.containsKey(r'$ref')) {
      itemType = _refName(items[r'$ref'] as String);
      final bool isItemEnum = enumNames.contains(itemType);
      mapExpr = isItemEnum
          ? '(dynamic e) => $itemType.fromJson(e as String)'
          : '(dynamic e) => $itemType.fromJson(Map<String, dynamic>.from(e as Map<dynamic, dynamic>))';
      toMapExpr = '($itemType e) => e.toJson()';
    } else if (items['type'] == 'string') {
      itemType = 'String';
      mapExpr = '(dynamic e) => e as String';
    } else if (items['type'] == 'array' &&
        (items['items'] as Map<dynamic, dynamic>?)?['type'] == 'number') {
      itemType = 'List<double>';
      mapExpr =
          '(dynamic row) => (row as List<dynamic>).map<double>((dynamic v) => (v as num).toDouble()).toList()';
    } else if (items['type'] == 'object') {
      itemType = 'Map<String, dynamic>';
      mapExpr = '(dynamic e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>)';
    } else if (items.containsKey('anyOf')) {
      itemType = 'Object';
      mapExpr = '(dynamic e) => e as Object';
    } else {
      itemType = 'dynamic';
      mapExpr = '(dynamic e) => e';
    }

    final String listType = 'List<$itemType>';
    String? defaultExpr;
    String? fallbackExpr;
    if (_listFactoryDefaults.containsKey(compoundKey)) {
      final (String d, String f) = _listFactoryDefaults[compoundKey]!;
      defaultExpr = d;
      fallbackExpr = f;
    } else if (!isRequired && !hasNull) {
      defaultExpr = 'const <$itemType>[]';
      fallbackExpr = defaultExpr;
    }
    final bool nullable = hasNull;
    final bool reqParam = isRequired && defaultExpr == null;
    final String decodeList =
        "(json['$propKey'] as List<dynamic>).map<$itemType>($mapExpr).toList()";

    final String fromExpr;
    final String toExpr;
    if (nullable) {
      fromExpr = "json['$propKey'] == null ? null : $decodeList";
      toExpr = toMapExpr != null
          ? "if ($dartName case final v?) '$propKey': v.map($toMapExpr).toList(),"
          : "if ($dartName case final v?) '$propKey': v,";
    } else if (fallbackExpr != null) {
      fromExpr = "json['$propKey'] == null ? $fallbackExpr : $decodeList";
      toExpr = toMapExpr != null
          ? "'$propKey': $dartName.map($toMapExpr).toList(),"
          : "'$propKey': $dartName,";
    } else {
      fromExpr = decodeList;
      toExpr = toMapExpr != null
          ? "'$propKey': $dartName.map($toMapExpr).toList(),"
          : "'$propKey': $dartName,";
    }
    return _FieldInfo(
      jsonKey: propKey,
      dartName: dartName,
      dartType: nullable ? '$listType?' : listType,
      baseType: listType,
      nullable: nullable,
      requiredParam: reqParam,
      defaultExpr: defaultExpr,
      fromJsonExpr: fromExpr,
      toJsonExpr: toExpr,
    );
  }

  if (schemaType == 'object') {
    final Object? addProps = unwrapped['additionalProperties'];
    String mapType;
    String decodeMap;
    String encodeVal;
    String encodeNullableVal;

    if (addProps is Map<dynamic, dynamic> && addProps.containsKey(r'$ref')) {
      final String valType = _refName(addProps[r'$ref'] as String);
      mapType = 'Map<String, $valType>';
      decodeMap =
          "(json['$propKey'] as Map<dynamic, dynamic>).map<String, $valType>("
          '(dynamic k, dynamic v) => MapEntry<String, $valType>(k as String, '
          '$valType.fromJson(Map<String, dynamic>.from(v as Map<dynamic, dynamic>))))';
      encodeVal =
          '$dartName.map<String, dynamic>((String k, $valType v) => '
          'MapEntry<String, dynamic>(k, v.toJson()))';
      encodeNullableVal =
          'v.map<String, dynamic>((String k, $valType item) => '
          'MapEntry<String, dynamic>(k, item.toJson()))';
    } else if (addProps is Map<dynamic, dynamic> && addProps['type'] == 'string') {
      mapType = 'Map<String, String>';
      decodeMap =
          "(json['$propKey'] as Map<dynamic, dynamic>).map<String, String>("
          '(dynamic k, dynamic v) => MapEntry<String, String>(k as String, v as String))';
      encodeVal = dartName;
      encodeNullableVal = 'v';
    } else if (addProps is Map<dynamic, dynamic> &&
        addProps['type'] == 'object' &&
        addProps['additionalProperties'] is Map<dynamic, dynamic> &&
        (addProps['additionalProperties'] as Map<dynamic, dynamic>)['type'] == 'string') {
      mapType = 'Map<String, Map<String, String>>';
      decodeMap =
          "(json['$propKey'] as Map<dynamic, dynamic>).map<String, Map<String, String>>("
          '(dynamic k, dynamic v) => MapEntry<String, Map<String, String>>('
          'k as String, (v as Map<dynamic, dynamic>).map<String, String>('
          '(dynamic ik, dynamic iv) => MapEntry<String, String>(ik as String, iv as String))))';
      encodeVal = dartName;
      encodeNullableVal = 'v';
    } else {
      mapType = 'Map<String, dynamic>';
      decodeMap = "Map<String, dynamic>.from(json['$propKey'] as Map<dynamic, dynamic>)";
      encodeVal = dartName;
      encodeNullableVal = 'v';
    }

    final bool isOptionalPlainObject = !isRequired && addProps == null;
    final bool nullable = hasNull || isOptionalPlainObject;
    final String? defaultExpr =
        (isRequired || nullable) ? null : 'const ${mapType.replaceFirst('Map<', '<')}{}';
    final bool reqParam = isRequired && defaultExpr == null;
    final String fromExpr = nullable
        ? "json['$propKey'] == null ? null : $decodeMap"
        : (defaultExpr != null ? "json['$propKey'] == null ? $defaultExpr : $decodeMap" : decodeMap);
    final String toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': $encodeNullableVal,"
        : "'$propKey': $encodeVal,";

    return _FieldInfo(
      jsonKey: propKey,
      dartName: dartName,
      dartType: nullable ? '$mapType?' : mapType,
      baseType: mapType,
      nullable: nullable,
      requiredParam: reqParam,
      defaultExpr: defaultExpr,
      fromJsonExpr: fromExpr,
      toJsonExpr: toExpr,
    );
  }

  if (schemaType == 'string' && unwrapped['format'] == 'date-time') {
    final bool nullable = hasNull || !isRequired;
    final String fromExpr = nullable
        ? "json['$propKey'] == null ? null : DateTime.parse(json['$propKey'] as String)"
        : "DateTime.parse(json['$propKey'] as String)";
    final String toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': v.toUtc().toIso8601String(),"
        : "'$propKey': $dartName.toUtc().toIso8601String(),";
    return _FieldInfo(
      jsonKey: propKey,
      dartName: dartName,
      dartType: nullable ? 'DateTime?' : 'DateTime',
      baseType: 'DateTime',
      nullable: nullable,
      requiredParam: isRequired,
      defaultExpr: null,
      fromJsonExpr: fromExpr,
      toJsonExpr: toExpr,
    );
  }

  final Object? rawDefault =
      propSchema.containsKey('default') ? propSchema['default'] : unwrapped['default'];
  String baseType;
  String? defaultExpr;
  bool nullable;
  bool reqParam;
  String fromExpr;
  String toExpr;

  if (schemaType == 'string') {
    baseType = 'String';
    defaultExpr = rawDefault != null ? escapeDartString(rawDefault.toString()) : null;
    nullable = hasNull || (!isRequired && defaultExpr == null);
    reqParam = isRequired && defaultExpr == null;
    fromExpr = nullable
        ? "json['$propKey'] as String?"
        : (defaultExpr != null
            ? "json['$propKey'] as String? ?? $defaultExpr"
            : "json['$propKey'] as String");
    toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': v,"
        : "'$propKey': $dartName,";
  } else if (schemaType == 'integer') {
    baseType = 'int';
    defaultExpr = rawDefault != null ? (rawDefault as num).toInt().toString() : null;
    nullable = hasNull || (!isRequired && defaultExpr == null);
    reqParam = isRequired && defaultExpr == null;
    fromExpr = nullable
        ? "(json['$propKey'] as num?)?.toInt()"
        : (defaultExpr != null
            ? "(json['$propKey'] as num?)?.toInt() ?? $defaultExpr"
            : "(json['$propKey'] as num).toInt()");
    toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': v,"
        : "'$propKey': $dartName,";
  } else if (schemaType == 'number') {
    baseType = 'double';
    defaultExpr = rawDefault != null ? (rawDefault as num).toDouble().toString() : null;
    nullable = hasNull || (!isRequired && defaultExpr == null);
    reqParam = isRequired && defaultExpr == null;
    fromExpr = nullable
        ? "(json['$propKey'] as num?)?.toDouble()"
        : (defaultExpr != null
            ? "(json['$propKey'] as num?)?.toDouble() ?? $defaultExpr"
            : "(json['$propKey'] as num).toDouble()");
    toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': v,"
        : "'$propKey': $dartName,";
  } else if (schemaType == 'boolean') {
    baseType = 'bool';
    defaultExpr = rawDefault != null ? ((rawDefault as bool) ? 'true' : 'false') : null;
    nullable = hasNull || (!isRequired && defaultExpr == null);
    reqParam = isRequired && defaultExpr == null;
    fromExpr = nullable
        ? "json['$propKey'] as bool?"
        : (defaultExpr != null
            ? "json['$propKey'] as bool? ?? $defaultExpr"
            : "json['$propKey'] as bool");
    toExpr = nullable
        ? "if ($dartName case final v?) '$propKey': v,"
        : "'$propKey': $dartName,";
  } else {
    baseType = 'Object';
    defaultExpr = null;
    nullable = true;
    reqParam = false;
    fromExpr = "json['$propKey']";
    toExpr = "if ($dartName case final v?) '$propKey': v,";
  }

  final String dartType =
      ((nullable && !hasExplicitDefault) || (hasNull && defaultExpr == null))
          ? '$baseType?'
          : baseType;
  return _FieldInfo(
    jsonKey: propKey,
    dartName: dartName,
    dartType: dartType,
    baseType: baseType,
    nullable: nullable,
    requiredParam: reqParam,
    defaultExpr: defaultExpr,
    fromJsonExpr: fromExpr,
    toJsonExpr: toExpr,
  );
}

List<String> _renderEnum(String name, List<String> values, String description) {
  final List<String> lines = <String>[];
  if (description.isNotEmpty) {
    lines.add('/// $description');
  }
  lines.add('enum $name {');
  for (int idx = 0; idx < values.length; idx++) {
    final String val = values[idx];
    final String member = snakeToCamel(val);
    final String sep = idx == values.length - 1 ? ';' : ',';
    lines.add('  $member(${escapeDartString(val)})$sep');
  }
  lines.add('');
  lines.add('  const $name(this.value);');
  lines.add('  final String value;');
  lines.add('');
  lines.add('  String toJson() => value;');
  lines.add('');
  lines.add('  static $name fromJson(String raw) {');
  lines.add('    for (final $name item in values) {');
  lines.add('      if (item.value == raw) {');
  lines.add('        return item;');
  lines.add('      }');
  lines.add('    }');
  lines.add("    throw ArgumentError.value(raw, '$name', 'Unknown $name value: \$raw');");
  lines.add('  }');
  lines.add('}');
  return lines;
}

List<String> _renderClass(
  String name,
  Map<String, dynamic> schema,
  Map<String, dynamic> allSchemas,
  Set<String> enumNames,
) {
  final Map<String, dynamic> props = Map<String, dynamic>.from(
    (schema['properties'] as Map<dynamic, dynamic>?) ?? <String, dynamic>{},
  );
  final Set<String> requiredKeys = ((schema['required'] as List<dynamic>?) ?? <dynamic>[])
      .map<String>((dynamic e) => e as String)
      .toSet();
  final List<String> sortedKeys = props.keys.toList()..sort();
  final List<_FieldInfo> fields = sortedKeys
      .map<_FieldInfo>(
        (String propKey) => _resolveField(
          name,
          propKey,
          Map<String, dynamic>.from(props[propKey] as Map<dynamic, dynamic>),
          requiredKeys.contains(propKey),
          allSchemas,
          enumNames,
        ),
      )
      .toList();

  final List<String> lines = <String>[];
  final String desc = ((schema['description'] as String?) ?? '').trim();
  if (desc.isNotEmpty) {
    lines.add('/// $desc');
  }
  lines.add('class $name {');
  if (fields.isEmpty) {
    lines.add('  const $name();');
  } else {
    lines.add('  const $name({');
    for (final _FieldInfo f in fields) {
      if (f.requiredParam) {
        lines.add('    required this.${f.dartName},');
      } else if (f.defaultExpr != null) {
        lines.add('    this.${f.dartName} = ${f.defaultExpr},');
      } else {
        lines.add('    this.${f.dartName},');
      }
    }
    lines.add('  });');
    lines.add('');
    for (final _FieldInfo f in fields) {
      lines.add('  final ${f.dartType} ${f.dartName};');
    }
  }

  lines.add('');
  lines.add('  factory $name.fromJson(Map<String, dynamic> json) {');
  lines.add('    return $name(');
  for (final _FieldInfo f in fields) {
    lines.add('      ${f.dartName}: ${f.fromJsonExpr},');
  }
  lines.add('    );');
  lines.add('  }');

  lines.add('');
  lines.add('  Map<String, dynamic> toJson() {');
  lines.add('    return <String, dynamic>{');
  for (final _FieldInfo f in fields) {
    lines.add('      ${f.toJsonExpr}');
  }
  lines.add('    };');
  lines.add('  }');

  if (fields.isNotEmpty) {
    lines.add('');
    lines.add('  $name copyWith({');
    for (final _FieldInfo f in fields) {
      if (f.nullable) {
        lines.add('    Object? ${f.dartName} = _unset,');
      } else {
        lines.add('    ${f.baseType}? ${f.dartName},');
      }
    }
    lines.add('  }) {');
    lines.add('    return $name(');
    for (final _FieldInfo f in fields) {
      if (f.nullable) {
        final String castExpr = f.dartType == 'Object?'
            ? f.dartName
            : '${f.dartName} as ${f.dartType}';
        lines.add(
          '      ${f.dartName}: identical(${f.dartName}, _unset) '
          '? this.${f.dartName} : $castExpr,',
        );
      } else {
        lines.add('      ${f.dartName}: ${f.dartName} ?? this.${f.dartName},');
      }
    }
    lines.add('    );');
    lines.add('  }');
  }

  lines.add('}');
  return lines;
}

String generateDartSource(Map<String, dynamic> openapiSchema) {
  final Map<String, dynamic> components =
      Map<String, dynamic>.from(openapiSchema['components'] as Map<dynamic, dynamic>);
  final Map<String, dynamic> schemas =
      Map<String, dynamic>.from(components['schemas'] as Map<dynamic, dynamic>);

  final Map<String, (List<String>, String)> enumDefs = <String, (List<String>, String)>{};
  final Map<String, Map<String, dynamic>> objectSchemas = <String, Map<String, dynamic>>{};

  for (final MapEntry<String, dynamic> entry in schemas.entries) {
    final String name = entry.key;
    final Map<String, dynamic> schema =
        Map<String, dynamic>.from(entry.value as Map<dynamic, dynamic>);
    if (schema.containsKey('enum')) {
      enumDefs[name] = (
        (schema['enum'] as List<dynamic>).map<String>((dynamic e) => e.toString()).toList(),
        ((schema['description'] as String?) ?? '').trim(),
      );
    } else {
      objectSchemas[name] = schema;
      final Map<String, dynamic> props = Map<String, dynamic>.from(
        (schema['properties'] as Map<dynamic, dynamic>?) ?? <String, dynamic>{},
      );
      for (final MapEntry<String, dynamic> propEntry in props.entries) {
        final String compound = '$name.${propEntry.key}';
        final Map<String, dynamic> propSchema =
            Map<String, dynamic>.from(propEntry.value as Map<dynamic, dynamic>);
        if (_inlineEnumNames.containsKey(compound) && propSchema.containsKey('enum')) {
          final (String synthName, String synthDesc) = _inlineEnumNames[compound]!;
          enumDefs[synthName] = (
            (propSchema['enum'] as List<dynamic>)
                .map<String>((dynamic e) => e.toString())
                .toList(),
            synthDesc,
          );
        }
      }
    }
  }

  final Set<String> enumNames = enumDefs.keys.toSet();
  final List<String> out = <String>[
    '// GENERATED CODE - DO NOT MODIFY BY HAND.',
    "// Generated deterministically from backend/openapi.json (OpenAPI ${openapiSchema['openapi'] ?? '3.1.0'}).",
    '//',
    '// Keep 1:1 parity with FastAPI / Pydantic v2 schemas via:',
    '//   python backend/scripts/generate_dart_models.py',
    '//   dart run tool/generate_openapi_models.dart',
    '',
    'const Object _unset = Object();',
    '',
  ];

  final List<String> sortedEnums = enumDefs.keys.toList()..sort();
  for (final String enumName in sortedEnums) {
    final (List<String> values, String desc) = enumDefs[enumName]!;
    out.addAll(_renderEnum(enumName, values, desc));
    out.add('');
  }

  out.addAll(<String>[
    '/// Supported values for `InferenceBinding.primaryProvider`.',
    'abstract final class PrimaryProviderConstants {',
    "  static const String firestoreNative = 'firestore_native';",
    '',
    '  static final List<String> decisionProviders = <String>[',
    '    for (final DecisionProvider p in DecisionProvider.values) p.value,',
    '  ];',
    '',
    '  static final List<String> generativeProviders = <String>[',
    '    for (final GenerativeProvider p in GenerativeProvider.values) p.value,',
    '  ];',
    '',
    '  static final List<String> allValues = <String>[',
    '    firestoreNative,',
    '    ...decisionProviders,',
    '    ...generativeProviders,',
    '  ];',
    '}',
    '',
    '/// Returns true when [modelName] or [modelTier] resolves to argon/carbon.',
    'bool isArgonOrCarbonModel({',
    '  String? modelName,',
    '  ModelTier modelTier = ModelTier.low,',
    '}) {',
    '  if (modelName != null && modelName.trim().isNotEmpty) {',
    '    final String lower = modelName.toLowerCase();',
    "    return lower.contains('argon') || lower.contains('carbon');",
    '  }',
    '  return modelTier == ModelTier.mid || modelTier == ModelTier.high;',
    '}',
    '',
    '/// Returns supported [ReasoningEffort] levels for a given model/tier/endpoint.',
    'List<ReasoningEffort> allowedEffortsForModel({',
    '  String? modelName,',
    '  ModelTier modelTier = ModelTier.low,',
    '  String? provider,',
    '}) {',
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
    '    return const <ReasoningEffort>[];',
    '  }',
    '  if (lower.isEmpty) {',
    '    return const <ReasoningEffort>[];',
    '  }',
    "  if (lower.contains('argon') || lower.contains('carbon')) {",
    '    return const <ReasoningEffort>[',
    '      ReasoningEffort.low,',
    '      ReasoningEffort.medium,',
    '      ReasoningEffort.high,',
    '    ];',
    '  }',
    "  if (lower.contains('hydrogen') ||",
    "      ((providerLower.isEmpty ||",
    "              providerLower == 'gemini_ai_studio' ||",
    "              providerLower == 'vertex_ai') &&",
    "          (lower.contains('gemini-2.5') ||",
    "              lower.contains('gemini-3') ||",
    "              lower.contains('gemini-4') ||",
    "              lower.contains('flash-thinking') ||",
    "              lower.contains('thinking')))) {",
    '    return const <ReasoningEffort>[',
    '      ReasoningEffort.minimal,',
    '      ReasoningEffort.low,',
    '      ReasoningEffort.medium,',
    '      ReasoningEffort.high,',
    '      ReasoningEffort.xhigh,',
    '    ];',
    '  }',
    "  if (providerLower == 'ollama_local' || lower.contains(':')) {",
    "    if (lower.contains('qwen3') ||",
    "        lower.contains('deepseek-r1') ||",
    "        lower.contains('qwq') ||",
    "        lower.contains('gpt-oss') ||",
    "        lower.contains('thinking')) {",
    '      return const <ReasoningEffort>[',
    '        ReasoningEffort.minimal,',
    '        ReasoningEffort.low,',
    '        ReasoningEffort.medium,',
    '        ReasoningEffort.high,',
    '      ];',
    '    }',
    '    return const <ReasoningEffort>[];',
    '  }',
    "  if (providerLower.isEmpty || providerLower == 'byok_openai_compatible') {",
    "    if (lower.contains('o1') ||",
    "        lower.contains('o3') ||",
    "        lower.contains('o4') ||",
    "        lower.contains('deepseek-r1') ||",
    "        lower.contains('qwq')) {",
    '      return const <ReasoningEffort>[',
    '        ReasoningEffort.low,',
    '        ReasoningEffort.medium,',
    '        ReasoningEffort.high,',
    '      ];',
    '    }',
    "    if (lower.contains('gpt-5') || lower.contains('gpt-6')) {",
    '      return const <ReasoningEffort>[',
    '        ReasoningEffort.minimal,',
    '        ReasoningEffort.low,',
    '        ReasoningEffort.medium,',
    '        ReasoningEffort.high,',
    '        ReasoningEffort.xhigh,',
    '      ];',
    '    }',
    '  }',
    '  return const <ReasoningEffort>[];',
    '}',
    '',
    '/// Validates that [reasoningEffort] is supported by [modelName] / [modelTier].',
    '/// Mirrors `validate_model_and_effort` in `backend/app/schemas/inference.py`.',
    'void validateModelAndEffort({',
    '  String? modelName,',
    '  required ModelTier modelTier,',
    '  ReasoningEffort? reasoningEffort,',
    '  String? provider,',
    '}) {',
    '  if (reasoningEffort == null) {',
    '    return;',
    '  }',
    "  final String cleanModel = (modelName ?? '').trim();",
    "  final String providerLower = (provider ?? '').trim().toLowerCase();",
    '  final List<ReasoningEffort> allowed;',
    '  final String target;',
    '  final bool argonOrCarbon;',
    '  if (cleanModel.isNotEmpty) {',
    '    allowed = allowedEffortsForModel(',
    '      modelName: cleanModel,',
    '      modelTier: modelTier,',
    '      provider: provider,',
    '    );',
    '    target = cleanModel;',
    '    final String lower = cleanModel.toLowerCase();',
    "    argonOrCarbon = lower.contains('argon') || lower.contains('carbon');",
    '  } else {',
    "    if (providerLower == 'gemini_decisions' ||",
    "        providerLower == 'cloudflare_clef' ||",
    "        providerLower == 'jev_api' ||",
    "        providerLower == 'calibrated_fallback') {",
    '      allowed = const <ReasoningEffort>[];',
    '    } else if (modelTier == ModelTier.mid || modelTier == ModelTier.high) {',
    '      allowed = const <ReasoningEffort>[',
    '        ReasoningEffort.low,',
    '        ReasoningEffort.medium,',
    '        ReasoningEffort.high,',
    '      ];',
    '    } else {',
    '      allowed = const <ReasoningEffort>[',
    '        ReasoningEffort.minimal,',
    '        ReasoningEffort.low,',
    '        ReasoningEffort.medium,',
    '        ReasoningEffort.high,',
    '        ReasoningEffort.xhigh,',
    '      ];',
    '    }',
    r"    target = 'tier:${modelTier.value}';",
    '    argonOrCarbon = modelTier == ModelTier.mid || modelTier == ModelTier.high;',
    '  }',
    '  if (!allowed.contains(reasoningEffort)) {',
    '    if (argonOrCarbon) {',
    '      throw ArgumentError.value(',
    '        reasoningEffort.value,',
    "        'reasoningEffort',",
    r"""        "Reasoning effort '${reasoningEffort.value}' is only supported on " """,
    r"""            "hydrogen (low tier), not on '$target'.",""",
    '      );',
    '    }',
    '    throw ArgumentError.value(',
    '      reasoningEffort.value,',
    "      'reasoningEffort',",
    r"""      "Reasoning effort '${reasoningEffort.value}' is not supported on '$target'.",""",
    '    );',
    '  }',
    '}',
    '',
  ]);

  final List<String> sortedClasses = objectSchemas.keys.toList()..sort();
  for (final String className in sortedClasses) {
    out.addAll(_renderClass(className, objectSchemas[className]!, schemas, enumNames));
    out.add('');
  }

  return out.join('\n');
}

void main(List<String> args) {
  final File openapiFile = File('../backend/openapi.json').existsSync()
      ? File('../backend/openapi.json')
      : File('backend/openapi.json');
  if (!openapiFile.existsSync()) {
    stderr.writeln('Could not locate backend/openapi.json');
    exitCode = 1;
    return;
  }
  final File outputFile = File('lib/data/models/openapi_models.dart').parent.existsSync()
      ? File('lib/data/models/openapi_models.dart')
      : File('admin_panel/lib/data/models/openapi_models.dart');

  final Map<String, dynamic> decoded =
      jsonDecode(openapiFile.readAsStringSync()) as Map<String, dynamic>;
  final String generated = generateDartSource(decoded).replaceAll('\r\n', '\n');
  outputFile.parent.createSync(recursive: true);
  outputFile.writeAsStringSync(generated);
  stdout.writeln('Generated Dart OpenAPI models at ${outputFile.path}');
}
