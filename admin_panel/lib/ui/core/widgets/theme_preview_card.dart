import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';
import '../utils/wcag_contrast.dart';
import 'custom_style_creator_dialog.dart';

/// Visual palette and layout metadata for a curated design system preset.
class DesignThemePresetTokens {
  const DesignThemePresetTokens({
    required this.label,
    required this.subtitle,
    required this.background,
    required this.surface,
    required this.primary,
    required this.accent,
    required this.text,
    required this.muted,
    required this.border,
    required this.activeBg,
    required this.activeText,
    required this.radius,
    required this.isDark,
    required this.fontLabel,
  });

  final String label;
  final String subtitle;
  final Color background;
  final Color surface;
  final Color primary;
  final Color accent;
  final Color text;
  final Color muted;
  final Color border;
  final Color activeBg;
  final Color activeText;
  final double radius;
  final bool isDark;
  final String fontLabel;

  static DesignThemePresetTokens fromCustomStyle(CustomStyleTheme style) {
    final DesignThemePresetTokens base = of(style.basePreset);
    final Color primary = parseHexColor(style.primaryColor) ?? base.primary;
    return DesignThemePresetTokens(
      label: style.name,
      subtitle: style.description.isNotEmpty
          ? style.description
          : 'Estilo personalizado (${style.basePreset.value})',
      background: parseHexColor(style.backgroundColor) ?? base.background,
      surface: parseHexColor(style.surfaceColor) ?? base.surface,
      primary: primary,
      accent: parseHexColor(style.accentColor) ?? base.accent,
      text: parseHexColor(style.textColor) ?? base.text,
      muted: parseHexColor(style.mutedTextColor) ?? base.muted,
      border: base.border,
      activeBg: parseHexColor(style.activeBgColor) ?? primary,
      activeText: parseHexColor(style.activeTextColor) ?? base.activeText,
      radius: style.borderRadiusPx.toDouble().clamp(0, 28),
      isDark: base.isDark,
      fontLabel: '${style.fontHeading} · ${style.fontBody}',
    );
  }

  static DesignThemePresetTokens of(StyleTheme theme) {
    return switch (theme) {
      StyleTheme.minimal => const DesignThemePresetTokens(
          label: 'Minimal',
          subtitle: 'Claro limpio editorial',
          background: Color(0xFFFFFFFF),
          surface: Color(0xFFF4F4F5),
          primary: Color(0xFF18181B),
          accent: Color(0xFF2563EB),
          text: Color(0xFF09090B),
          muted: Color(0xFF52525B),
          border: Color(0xFFE4E4E7),
          activeBg: Color(0xFF18181B),
          activeText: Color(0xFFFFFFFF),
          radius: 8,
          isDark: false,
          fontLabel: 'Inter · Sans',
        ),
      StyleTheme.terminal => const DesignThemePresetTokens(
          label: 'Terminal',
          subtitle: 'Monoespaciado fósforo verde',
          background: Color(0xFF09090B),
          surface: Color(0xFF18181B),
          primary: Color(0xFF22C55E),
          accent: Color(0xFF10B981),
          text: Color(0xFFE4E4E7),
          muted: Color(0xFFA1A1AA),
          border: Color(0xFF14532D),
          activeBg: Color(0xFF22C55E),
          activeText: Color(0xFF09090B),
          radius: 4,
          isDark: true,
          fontLabel: 'JetBrains Mono',
        ),
      StyleTheme.bento => const DesignThemePresetTokens(
          label: 'Bento',
          subtitle: 'Tarjetas modulares en grid',
          background: Color(0xFF0B0F19),
          surface: Color(0xFF111827),
          primary: Color(0xFF2563EB),
          accent: Color(0xFF10B981),
          text: Color(0xFFF8FAFC),
          muted: Color(0xFF94A3B8),
          border: Color(0xFF1E293B),
          activeBg: Color(0xFF2563EB),
          activeText: Color(0xFFFFFFFF),
          radius: 16,
          isDark: true,
          fontLabel: 'Plus Jakarta Sans',
        ),
      StyleTheme.brutalist => const DesignThemePresetTokens(
          label: 'Brutalist',
          subtitle: 'Alto contraste geométrico',
          background: Color(0xFFFFFBEB),
          surface: Color(0xFFFEF3C7),
          primary: Color(0xFFB91C1C),
          accent: Color(0xFFCA8A04),
          text: Color(0xFF111827),
          muted: Color(0xFF374151),
          border: Color(0xFF111827),
          activeBg: Color(0xFF111827),
          activeText: Color(0xFFFFFBEB),
          radius: 0,
          isDark: false,
          fontLabel: 'Space Grotesk',
        ),
      StyleTheme.obsidian => const DesignThemePresetTokens(
          label: 'Obsidian',
          subtitle: 'Estudio oscuro ejecutivo',
          background: Color(0xFF101319),
          surface: Color(0xFF171B23),
          primary: Color(0xFF635BFF),
          accent: Color(0xFF10B981),
          text: Color(0xFFFAFAFA),
          muted: Color(0xFFA1A1AA),
          border: Color(0xFF27272A),
          activeBg: Color(0xFF635BFF),
          activeText: Color(0xFFFFFFFF),
          radius: 12,
          isDark: true,
          fontLabel: 'Inter · Tight',
        ),
      StyleTheme.editorial => const DesignThemePresetTokens(
          label: 'Editorial',
          subtitle: 'Revista serif cálida',
          background: Color(0xFFFAF7F2),
          surface: Color(0xFFFFFFFF),
          primary: Color(0xFF9F1239),
          accent: Color(0xFFD97706),
          text: Color(0xFF1C1917),
          muted: Color(0xFF57534E),
          border: Color(0xFFE7E5E4),
          activeBg: Color(0xFF9F1239),
          activeText: Color(0xFFFFFFFF),
          radius: 6,
          isDark: false,
          fontLabel: 'Georgia · Serif',
        ),
      StyleTheme.swiss => const DesignThemePresetTokens(
          label: 'Swiss',
          subtitle: 'Tipografía suiza de alta precisión',
          background: Color(0xFFF5F5F4),
          surface: Color(0xFFFFFFFF),
          primary: Color(0xFFDC2626),
          accent: Color(0xFF111827),
          text: Color(0xFF09090B),
          muted: Color(0xFF52525B),
          border: Color(0xFFD4D4D8),
          activeBg: Color(0xFFDC2626),
          activeText: Color(0xFFFFFFFF),
          radius: 2,
          isDark: false,
          fontLabel: 'Helvetica Neue',
        ),
      StyleTheme.nordic => const DesignThemePresetTokens(
          label: 'Nordic',
          subtitle: 'Superficies árticas equilibradas',
          background: Color(0xFFF1F5F9),
          surface: Color(0xFFFFFFFF),
          primary: Color(0xFF0369A1),
          accent: Color(0xFF0F766E),
          text: Color(0xFF0F172A),
          muted: Color(0xFF475569),
          border: Color(0xFFCBD5E1),
          activeBg: Color(0xFF0369A1),
          activeText: Color(0xFFFFFFFF),
          radius: 14,
          isDark: false,
          fontLabel: 'Manrope · Clean',
        ),
      StyleTheme.showcase => const DesignThemePresetTokens(
          label: 'Showcase',
          subtitle: 'Editorial de alto contraste',
          background: Color(0xFFFFFFFF),
          surface: Color(0xFFF5F5F5),
          primary: Color(0xFF111111),
          accent: Color(0xFF2563EB),
          text: Color(0xFF111111),
          muted: Color(0xFF52525B),
          border: Color(0xFFE4E4E7),
          activeBg: Color(0xFF111111),
          activeText: Color(0xFFFFFFFF),
          radius: 20,
          isDark: false,
          fontLabel: 'Plus Jakarta · Studio',
        ),
    };
  }
}

Color? _tryParseHex(String? raw) => raw == null ? null : parseHexColor(raw);

/// Interactive design preset & custom WCAG AA theme selector, live mini-site preview, and DESIGN.md importer.
class ThemePreviewCard extends StatefulWidget {
  const ThemePreviewCard({
    super.key,
    this.keyPrefix = '',
    required this.selectedTheme,
    required this.onThemeChanged,
    this.selectedStyleId,
    this.availableStyles = const <CustomStyleTheme>[],
    this.showThemeSelector = true,
    this.selectableStyleIds = const <String>[],
    this.onStyleSelected,
    this.onShowThemeSelectorChanged,
    this.onSelectableStyleIdsChanged,
    this.onCreateCustomStyle,
    this.onGenerateCustomStyleWithAi,
    this.onParseDesignMd,
    this.onDeleteCustomStyle,
    this.creationConnections = const <InferenceConnectionItem>[],
    this.customTokens,
    this.initialDesignMd = '',
    this.onImportDesignMd,
    this.isImporting = false,
  });

  final String keyPrefix;
  final StyleTheme selectedTheme;
  final ValueChanged<StyleTheme> onThemeChanged;
  final String? selectedStyleId;
  final List<CustomStyleTheme> availableStyles;
  final bool showThemeSelector;
  final List<String> selectableStyleIds;
  final ValueChanged<CustomStyleTheme>? onStyleSelected;
  final ValueChanged<bool>? onShowThemeSelectorChanged;
  final ValueChanged<List<String>>? onSelectableStyleIdsChanged;
  final Future<CustomStyleTheme?> Function(CreateStyleRequest request)?
      onCreateCustomStyle;
  final Future<GenerateStyleResponse?> Function(GenerateStyleRequest request)?
      onGenerateCustomStyleWithAi;
  final Future<ParseDesignMdResponse?> Function(
    String rawMarkdown,
    StyleTheme baseTheme,
  )? onParseDesignMd;
  final Future<void> Function(String styleId)? onDeleteCustomStyle;
  final List<InferenceConnectionItem> creationConnections;
  final DesignTokens? customTokens;
  final String initialDesignMd;
  final Future<void> Function(String rawMarkdown)? onImportDesignMd;
  final bool isImporting;

  @override
  State<ThemePreviewCard> createState() => _ThemePreviewCardState();
}

class _ThemePreviewCardState extends State<ThemePreviewCard> {
  CustomStyleTheme? _activeCustomStyle() {
    final String cleanId = (widget.selectedStyleId ?? '').trim();
    if (cleanId.isNotEmpty) {
      for (final CustomStyleTheme s in widget.availableStyles) {
        if (s.styleId == cleanId) {
          return s;
        }
      }
    }
    return null;
  }

  Future<void> _openCreatorDialog(BuildContext context) async {
    if (widget.onCreateCustomStyle == null ||
        widget.onGenerateCustomStyleWithAi == null) {
      return;
    }
    final CustomStyleTheme? created = await showDialog<CustomStyleTheme>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) {
        return CustomStyleCreatorDialog(
          onCreateManual: widget.onCreateCustomStyle!,
          onGenerateWithAi: widget.onGenerateCustomStyleWithAi!,
          onParseDesignMd: widget.onParseDesignMd,
          creationConnections: widget.creationConnections,
        );
      },
    );
    if (created != null) {
      widget.onStyleSelected?.call(created);
      widget.onThemeChanged(created.basePreset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CustomStyleTheme? activeCustom = _activeCustomStyle();
    final DesignThemePresetTokens base = activeCustom != null
        ? DesignThemePresetTokens.fromCustomStyle(activeCustom)
        : DesignThemePresetTokens.of(widget.selectedTheme);
    final DesignTokens? ct = widget.customTokens;
    final bool hasCustomDesignMd = ct != null &&
        ((ct.customDesignMd?.trim().isNotEmpty ?? false) ||
            ct.customCssVars.isNotEmpty);
    final Color bg = hasCustomDesignMd
        ? (_tryParseHex(ct.backgroundColor) ?? base.background)
        : base.background;
    final Color surface = hasCustomDesignMd
        ? (_tryParseHex(ct.surfaceColor) ?? base.surface)
        : base.surface;
    final Color primary = hasCustomDesignMd
        ? (_tryParseHex(ct.primaryColor) ?? base.primary)
        : base.primary;
    final Color accent = hasCustomDesignMd
        ? (_tryParseHex(ct.accentColor) ?? base.accent)
        : base.accent;
    final Color text = hasCustomDesignMd
        ? (_tryParseHex(ct.textColor) ?? base.text)
        : base.text;
    final Color muted = hasCustomDesignMd
        ? (_tryParseHex(ct.mutedColor) ?? base.muted)
        : base.muted;
    final Color border = hasCustomDesignMd
        ? (_tryParseHex(ct.borderColor) ?? base.border)
        : base.border;
    final double radius = hasCustomDesignMd
        ? ct.borderRadiusPx.toDouble().clamp(0, 28)
        : base.radius;
    final String fontLabel = hasCustomDesignMd
        ? '${ct.fontHeading} · ${ct.fontBody}'
        : base.fontLabel;
    final List<CustomStyleTheme> nonBuiltinStyles = widget.availableStyles
        .where((CustomStyleTheme s) => !s.isBuiltin)
        .toList();

    return Card(
      key: Key('${widget.keyPrefix}theme_preview_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.palette_outlined,
                        color: AdminColors.of(context).accent, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      'Sistema de Diseño (WCAG AA) y Previsualización',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (hasCustomDesignMd
                                ? AdminColors.of(context).accent
                                : AdminColors.of(context).primary)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        hasCustomDesignMd
                            ? 'DESIGN.md · ${ct.customCssVars.length} vars'
                            : '${base.label} (${base.fontLabel})',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (widget.onCreateCustomStyle != null &&
                        widget.onGenerateCustomStyleWithAi != null)
                      OutlinedButton.icon(
                        key: Key('${widget.keyPrefix}create_custom_style_button'),
                        onPressed: () => _openCreatorDialog(context),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Nuevo Estilo'),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Elige uno de los 9 presets curados, crea estilos propios WCAG AA (manual o IA), o importa un DESIGN.md / variables CSS sin consumir tokens.',
              style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ...StyleTheme.values.map((StyleTheme theme) {
                  final DesignThemePresetTokens t =
                      DesignThemePresetTokens.of(theme);
                  final bool selected =
                      activeCustom == null && widget.selectedTheme == theme;
                  return ChoiceChip(
                    key: Key('${widget.keyPrefix}theme_preset_${theme.value}'),
                    selected: selected,
                    onSelected: (_) {
                      final CustomStyleTheme? matchingBuiltin = widget
                          .availableStyles
                          .cast<CustomStyleTheme?>()
                          .firstWhere(
                            (CustomStyleTheme? s) =>
                                s != null && s.styleId == theme.value,
                            orElse: () => null,
                          );
                      if (matchingBuiltin != null) {
                        widget.onStyleSelected?.call(matchingBuiltin);
                      }
                      widget.onThemeChanged(theme);
                    },
                    avatar: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: t.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: t.accent, width: 2),
                      ),
                    ),
                    label: Text(t.label),
                  );
                }),
                ...nonBuiltinStyles.map((CustomStyleTheme custom) {
                  final bool selected = activeCustom?.styleId == custom.styleId;
                  final Color dotPrimary =
                      parseHexColor(custom.primaryColor) ?? AdminColors.of(context).primary;
                  final Color dotBg =
                      parseHexColor(custom.backgroundColor) ?? AdminColors.of(context).surface;
                  return InputChip(
                    key: Key('${widget.keyPrefix}theme_chip_${custom.styleId}'),
                    selected: selected,
                    avatar: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: dotBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: dotPrimary, width: 2.5),
                      ),
                    ),
                    label: Text('${custom.name} · Custom'),
                    onPressed: () {
                      widget.onStyleSelected?.call(custom);
                      widget.onThemeChanged(custom.basePreset);
                    },
                    onDeleted: widget.onDeleteCustomStyle != null
                        ? () => widget.onDeleteCustomStyle!(custom.styleId)
                        : null,
                    deleteButtonTooltipMessage: 'Eliminar estilo personalizado',
                  );
                }),
              ],
            ),
            if (widget.onShowThemeSelectorChanged != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AdminColors.of(context).surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AdminColors.of(context).borderSubtle),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    key: Key('${widget.keyPrefix}show_theme_selector_switch'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Mostrar selector de temas en la web pública',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Si se desactiva, el visitante usará el estilo elegido sin barra de cambio de tema.',
                      style: TextStyle(fontSize: 11.5, color: AdminColors.of(context).textMuted),
                    ),
                    value: widget.showThemeSelector,
                    onChanged: widget.onShowThemeSelectorChanged,
                  ),
                ),
              ),
              if (widget.showThemeSelector &&
                  widget.onSelectableStyleIdsChanged != null) ...<Widget>[
                const SizedBox(height: 10),
                _buildPublicSelectorFilter(
                  activeStyleId:
                      activeCustom?.styleId ?? widget.selectedTheme.value,
                  nonBuiltinStyles: nonBuiltinStyles,
                ),
              ],
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(radius == 0 ? 2 : radius),
                border: Border.all(
                    color: border,
                    width: widget.selectedTheme == StyleTheme.brutalist ? 2 : 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${base.label.toUpperCase()} · ${base.subtitle} ($fontLabel)',
                          style: TextStyle(
                            color: text,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            fontFamily: widget.selectedTheme == StyleTheme.terminal
                                ? 'monospace'
                                : null,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Row(
                        children: <Widget>[
                          _ColorDot(color: primary),
                          const SizedBox(width: 4),
                          _ColorDot(color: accent),
                          const SizedBox(width: 4),
                          _ColorDot(color: surface),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      Container(
                        width: 220,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Bloque Hero (.awb-hero)',
                              style: TextStyle(
                                color: primary,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Contenido libre HTML/CSS + tokens activos.',
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: base.activeBg,
                                borderRadius: BorderRadius.circular(
                                    (radius / 2).clamp(0, 10)),
                              ),
                              child: Text(
                                'Explorar Sitio →',
                                style: TextStyle(
                                  color: base.activeText,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 220,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(radius),
                          border: Border.all(color: border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Slot Especial & Semáforo',
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: <Widget>[
                                Icon(Icons.check_circle,
                                    color: accent, size: 14),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Catálogo / Evaluador / RAG',
                                    style: TextStyle(color: text, fontSize: 11),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: 0.84,
                              minHeight: 5,
                              backgroundColor: border,
                              valueColor: AlwaysStoppedAnimation<Color>(accent),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPublicSelectorFilter({
    required String activeStyleId,
    required List<CustomStyleTheme> nonBuiltinStyles,
  }) {
    final List<({String id, String label})> entries =
        <({String id, String label})>[
      for (final StyleTheme t in StyleTheme.values)
        (id: t.value, label: DesignThemePresetTokens.of(t).label),
      for (final CustomStyleTheme custom in nonBuiltinStyles)
        (id: custom.styleId, label: custom.name),
    ];
    final List<String> allIds =
        entries.map((({String id, String label}) e) => e.id).toList();
    final Set<String> selectedSet = widget.selectableStyleIds.isEmpty
        ? allIds.toSet()
        : <String>{...widget.selectableStyleIds, activeStyleId};

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AdminColors.of(context).borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  'Temas visibles en la web pública',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                key: Key('${widget.keyPrefix}selectable_styles_all_btn'),
                onPressed: () =>
                    widget.onSelectableStyleIdsChanged!(const <String>[]),
                child: const Text('Todos'),
              ),
              TextButton(
                key: Key('${widget.keyPrefix}selectable_styles_active_btn'),
                onPressed: () =>
                    widget.onSelectableStyleIdsChanged!(<String>[activeStyleId]),
                child: const Text('Solo activo'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: entries.map((({String id, String label}) e) {
              final bool isLockedActive = e.id == activeStyleId;
              final bool isSelected = isLockedActive || selectedSet.contains(e.id);
              return FilterChip(
                key: Key('${widget.keyPrefix}selectable_style_chip_${e.id}'),
                selected: isSelected,
                avatar: isLockedActive
                    ? const Icon(Icons.lock_outline, size: 14)
                    : null,
                label: Text(
                  isLockedActive ? '${e.label} (Activo)' : e.label,
                  style: const TextStyle(fontSize: 11.5),
                ),
                onSelected: isLockedActive
                    ? null
                    : (bool nextVal) {
                        final Set<String> next = Set<String>.from(selectedSet);
                        if (nextVal) {
                          next.add(e.id);
                        } else {
                          next.remove(e.id);
                        }
                        next.add(activeStyleId);
                        if (next.length >= allIds.length &&
                            allIds.every(next.contains)) {
                          widget.onSelectableStyleIdsChanged!(const <String>[]);
                        } else {
                          widget.onSelectableStyleIdsChanged!(next.toList());
                        }
                      },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 11,
      height: 11,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white24),
      ),
    );
  }
}
