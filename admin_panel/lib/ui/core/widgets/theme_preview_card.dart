import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';
import '../utils/wcag_contrast.dart';
import 'admin_widgets.dart';
import 'custom_style_creator_dialog.dart';

/// Visual palette and layout metadata for a *Styles Refero* theme preview.
class StyleReferoTokens {
  const StyleReferoTokens({
    required this.styleId,
    required this.theme,
    required this.displayName,
    required this.tagline,
    required this.backgroundColor,
    required this.surfaceColor,
    required this.borderColor,
    required this.primaryColor,
    required this.accentColor,
    required this.textColor,
    required this.mutedColor,
    required this.activeBgColor,
    required this.activeTextColor,
    required this.borderRadius,
    required this.borderWidth,
    required this.fontFamilyLabel,
  });

  final String styleId;
  final StyleTheme theme;
  final String displayName;
  final String tagline;
  final Color backgroundColor;
  final Color surfaceColor;
  final Color borderColor;
  final Color primaryColor;
  final Color accentColor;
  final Color textColor;
  final Color mutedColor;
  final Color activeBgColor;
  final Color activeTextColor;
  final double borderRadius;
  final double borderWidth;
  final String fontFamilyLabel;

  static StyleReferoTokens fromCustomStyle(CustomStyleTheme style) {
    final Color bg = parseHexColor(style.backgroundColor) ?? const Color(0xFF0B0F19);
    final Color surface = parseHexColor(style.surfaceColor) ?? const Color(0xFF111827);
    final Color primary = parseHexColor(style.primaryColor) ?? const Color(0xFF2563EB);
    final Color accent = parseHexColor(style.accentColor) ?? const Color(0xFF10B981);
    final Color text = parseHexColor(style.textColor) ?? const Color(0xFFF8FAFC);
    final Color muted = parseHexColor(style.mutedTextColor) ?? const Color(0xFF94A3B8);
    final Color activeBg = parseHexColor(style.activeBgColor) ?? primary;
    final Color activeText = parseHexColor(style.activeTextColor) ?? Colors.white;
    return StyleReferoTokens(
      styleId: style.styleId,
      theme: style.basePreset,
      displayName: style.name,
      tagline: style.description.isNotEmpty
          ? style.description
          : 'Estilo personalizado (${style.basePreset.value})',
      backgroundColor: bg,
      surfaceColor: surface,
      borderColor: style.basePreset == StyleTheme.brutalist
          ? text
          : Color.lerp(surface, text, 0.22) ?? AdminColors.border,
      primaryColor: primary,
      accentColor: accent,
      textColor: text,
      mutedColor: muted,
      activeBgColor: activeBg,
      activeTextColor: activeText,
      borderRadius: style.borderRadiusPx.toDouble(),
      borderWidth: style.basePreset == StyleTheme.brutalist ? 2.2 : 1.2,
      fontFamilyLabel: '${style.fontHeading} / ${style.fontBody}',
    );
  }

  static StyleReferoTokens of(StyleTheme theme) {
    return switch (theme) {
      StyleTheme.minimal => const StyleReferoTokens(
          styleId: 'minimal',
          theme: StyleTheme.minimal,
          displayName: 'Minimal Editorial',
          tagline: 'Aireado, alto contraste tipográfico, bordes sutiles.',
          backgroundColor: Color(0xFFFFFFFF),
          surfaceColor: Color(0xFFF4F4F5),
          borderColor: Color(0xFFE4E4E7),
          primaryColor: Color(0xFF18181B),
          accentColor: Color(0xFF2563EB),
          textColor: Color(0xFF18181B),
          mutedColor: Color(0xFF52525B),
          activeBgColor: Color(0xFF18181B),
          activeTextColor: Color(0xFFFFFFFF),
          borderRadius: 8,
          borderWidth: 1,
          fontFamilyLabel: 'Inter',
        ),
      StyleTheme.terminal => const StyleReferoTokens(
          styleId: 'terminal',
          theme: StyleTheme.terminal,
          displayName: 'Terminal Phosphor',
          tagline: 'Oscuro fosforescente, estética consola y monoespaciado.',
          backgroundColor: Color(0xFF09090B),
          surfaceColor: Color(0xFF18181B),
          borderColor: Color(0xFF22C55E),
          primaryColor: Color(0xFF22C55E),
          accentColor: Color(0xFF10B981),
          textColor: Color(0xFFF4F4F5),
          mutedColor: Color(0xFFA1A1AA),
          activeBgColor: Color(0xFF22C55E),
          activeTextColor: Color(0xFF09090B),
          borderRadius: 6,
          borderWidth: 1.4,
          fontFamilyLabel: 'JetBrains Mono',
        ),
      StyleTheme.bento => const StyleReferoTokens(
          styleId: 'bento',
          theme: StyleTheme.bento,
          displayName: 'Bento Studio',
          tagline: 'Celdas modulares redondeadas con cristal oscuro y acentos vivos.',
          backgroundColor: Color(0xFF0B0F19),
          surfaceColor: Color(0xFF111827),
          borderColor: Color(0xFF283552),
          primaryColor: Color(0xFF2563EB),
          accentColor: Color(0xFF10B981),
          textColor: Color(0xFFF8FAFC),
          mutedColor: Color(0xFF94A3B8),
          activeBgColor: Color(0xFF2563EB),
          activeTextColor: Color(0xFFFFFFFF),
          borderRadius: 12,
          borderWidth: 1.2,
          fontFamilyLabel: 'Space Grotesk + Inter',
        ),
      StyleTheme.brutalist => const StyleReferoTokens(
          styleId: 'brutalist',
          theme: StyleTheme.brutalist,
          displayName: 'Brutalist Poster',
          tagline: 'Bordes sólidos marcados, contraste radical y bloques geométricos.',
          backgroundColor: Color(0xFFFFFBEB),
          surfaceColor: Color(0xFFFEF3C7),
          borderColor: Color(0xFF18181B),
          primaryColor: Color(0xFFB91C1C),
          accentColor: Color(0xFFCA8A04),
          textColor: Color(0xFF18181B),
          mutedColor: Color(0xFF3F3F46),
          activeBgColor: Color(0xFF18181B),
          activeTextColor: Color(0xFFFEF08A),
          borderRadius: 0,
          borderWidth: 2.5,
          fontFamilyLabel: 'Space Grotesk / Inter',
        ),
    };
  }
}

/// Interactive *Styles Refero* + Custom WCAG AA Theme selector, public theme-selector switch, and live mini-site preview.
class ThemePreviewCard extends StatelessWidget {
  const ThemePreviewCard({
    super.key,
    this.keyPrefix = '',
    required this.selectedTheme,
    this.selectedStyleId,
    this.availableStyles = const <CustomStyleTheme>[],
    this.showThemeSelector = true,
    required this.onThemeSelected,
    this.onStyleSelected,
    this.onShowThemeSelectorChanged,
    this.onCreateCustomStyle,
    this.onGenerateCustomStyleWithAi,
    this.onDeleteCustomStyle,
    this.creationConnections = const <InferenceConnectionItem>[],
    this.siteTitle = 'Preview Multisitio Astro 5',
    this.showLiveCanvas = true,
  });

  final String keyPrefix;

  final StyleTheme selectedTheme;
  final String? selectedStyleId;
  final List<CustomStyleTheme> availableStyles;
  final bool showThemeSelector;
  final ValueChanged<StyleTheme> onThemeSelected;
  final ValueChanged<CustomStyleTheme>? onStyleSelected;
  final ValueChanged<bool>? onShowThemeSelectorChanged;
  final Future<CustomStyleTheme?> Function(CreateStyleRequest request)?
      onCreateCustomStyle;
  final Future<GenerateStyleResponse?> Function(GenerateStyleRequest request)?
      onGenerateCustomStyleWithAi;
  final Future<void> Function(String styleId)? onDeleteCustomStyle;
  final List<InferenceConnectionItem> creationConnections;
  final String siteTitle;
  final bool showLiveCanvas;

  CustomStyleTheme? _resolveActiveCustomStyle() {
    if (availableStyles.isEmpty) {
      return null;
    }
    final String targetId = (selectedStyleId ?? '').trim();
    if (targetId.isNotEmpty) {
      for (final CustomStyleTheme s in availableStyles) {
        if (s.styleId == targetId) {
          return s;
        }
      }
    }
    for (final CustomStyleTheme s in availableStyles) {
      if (s.styleId == selectedTheme.value || s.basePreset == selectedTheme) {
        return s;
      }
    }
    return availableStyles.first;
  }

  Future<void> _openCreatorDialog(BuildContext context) async {
    if (onCreateCustomStyle == null || onGenerateCustomStyleWithAi == null) {
      return;
    }
    final CustomStyleTheme? created = await showDialog<CustomStyleTheme>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) {
        return CustomStyleCreatorDialog(
          onCreateManual: onCreateCustomStyle!,
          onGenerateWithAi: onGenerateCustomStyleWithAi!,
          creationConnections: creationConnections,
        );
      },
    );
    if (created != null) {
      onStyleSelected?.call(created);
      onThemeSelected(created.basePreset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CustomStyleTheme? activeCustom = _resolveActiveCustomStyle();
    final StyleReferoTokens tokens = activeCustom != null
        ? StyleReferoTokens.fromCustomStyle(activeCustom)
        : StyleReferoTokens.of(selectedTheme);

    return Card(
      key: Key('${keyPrefix}theme_preview_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.palette_outlined, color: AdminColors.accent, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Estilos Visuales (WCAG AA) & Selector Público',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                if (onCreateCustomStyle != null &&
                    onGenerateCustomStyleWithAi != null)
                  OutlinedButton.icon(
                    key: Key('${keyPrefix}create_custom_style_button'),
                    onPressed: () => _openCreatorDialog(context),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+ Nuevo Estilo'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Elige uno de los presets o crea tus propios estilos con nombre (manual o con IA). El contraste WCAG AA se valida automáticamente.',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            if (availableStyles.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: availableStyles.map((CustomStyleTheme style) {
                  final bool isSelected = activeCustom?.styleId == style.styleId;
                  final Color dotBg =
                      parseHexColor(style.backgroundColor) ?? AdminColors.surface;
                  final Color dotPrimary =
                      parseHexColor(style.primaryColor) ?? AdminColors.primary;
                  return InputChip(
                    key: Key('${keyPrefix}theme_chip_${style.styleId}'),
                    avatar: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: dotBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: dotPrimary, width: 2.5),
                      ),
                    ),
                    label: Text(
                      style.isBuiltin ? style.name : '${style.name} · Custom',
                    ),
                    selected: isSelected,
                    onPressed: () {
                      onStyleSelected?.call(style);
                      onThemeSelected(style.basePreset);
                    },
                    onDeleted: (!style.isBuiltin && onDeleteCustomStyle != null)
                        ? () => onDeleteCustomStyle!(style.styleId)
                        : null,
                    deleteButtonTooltipMessage: 'Eliminar estilo personalizado',
                  );
                }).toList(),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: StyleTheme.values.map((StyleTheme theme) {
                  final StyleReferoTokens itemTokens = StyleReferoTokens.of(theme);
                  final bool isSelected = theme == selectedTheme;
                  return ChoiceChip(
                    key: Key('${keyPrefix}theme_chip_${theme.value}'),
                    label: Text(itemTokens.displayName),
                    selected: isSelected,
                    onSelected: (_) => onThemeSelected(theme),
                  );
                }).toList(),
              ),
            if (onShowThemeSelectorChanged != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AdminColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AdminColors.borderSubtle),
                ),
                child: SwitchListTile(
                  key: Key('${keyPrefix}show_theme_selector_switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Mostrar selector de temas en la web pública',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Si se desactiva, el visitante usará el estilo elegido sin barra de cambio de tema (el selector ES/EN sigue siempre visible).',
                    style: TextStyle(fontSize: 11.5, color: AdminColors.textMuted),
                  ),
                  value: showThemeSelector,
                  onChanged: onShowThemeSelectorChanged,
                ),
              ),
            ],
            if (showLiveCanvas) ...<Widget>[
              const SizedBox(height: 14),
              Container(
                key: Key('${keyPrefix}theme_live_canvas_${tokens.styleId}'),
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.backgroundColor,
                  borderRadius:
                      BorderRadius.circular(tokens.borderRadius == 0 ? 0 : 12),
                  border: Border.all(
                    color: tokens.borderColor,
                    width: tokens.borderWidth,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          siteTitle.isEmpty ? 'Sitio Web Público' : siteTitle,
                          style: TextStyle(
                            color: tokens.textColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.activeBgColor,
                                borderRadius:
                                    BorderRadius.circular(tokens.borderRadius),
                              ),
                              child: Text(
                                'ES',
                                style: TextStyle(
                                  color: tokens.activeTextColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'EN${showThemeSelector ? ' · Tema' : ''}',
                              style: TextStyle(
                                color: tokens.mutedColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${tokens.tagline} · ${tokens.fontFamilyLabel}',
                      style: TextStyle(color: tokens.mutedColor, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: <Widget>[
                        Container(
                          width: 240,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tokens.surfaceColor,
                            borderRadius:
                                BorderRadius.circular(tokens.borderRadius),
                            border: Border.all(
                              color: tokens.borderColor,
                              width: tokens.borderWidth,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Catálogo Estructurado',
                                style: TextStyle(
                                  color: tokens.textColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Fichas filtrables con fotos, vídeos y etiquetas.',
                                style: TextStyle(
                                  color: tokens.mutedColor,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 240,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tokens.surfaceColor,
                            borderRadius:
                                BorderRadius.circular(tokens.borderRadius),
                            border: Border.all(
                              color: tokens.borderColor,
                              width: tokens.borderWidth,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Icon(
                                    Icons.bolt,
                                    size: 14,
                                    color: tokens.accentColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      'Evaluador & Asistente',
                                      style: TextStyle(
                                        color: tokens.textColor,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Veredicto visual y síntesis documental.',
                                style: TextStyle(
                                  color: tokens.accentColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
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
          ],
        ),
      ),
    );
  }
}
