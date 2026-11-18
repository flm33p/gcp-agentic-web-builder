import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';

/// Visual palette and layout metadata for a *Styles Refero* theme preview.
class StyleReferoTokens {
  const StyleReferoTokens({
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
    required this.borderRadius,
    required this.borderWidth,
    required this.fontFamilyLabel,
  });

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
  final double borderRadius;
  final double borderWidth;
  final String fontFamilyLabel;

  static StyleReferoTokens of(StyleTheme theme) {
    return switch (theme) {
      StyleTheme.minimal => const StyleReferoTokens(
          theme: StyleTheme.minimal,
          displayName: 'Minimal (Editorial Clean)',
          tagline: 'Aireado, alto contraste tipográfico, bordes sutiles.',
          backgroundColor: Color(0xFFF8FAFC),
          surfaceColor: Color(0xFFFFFFFF),
          borderColor: Color(0xFFE2E8F0),
          primaryColor: Color(0xFF0F172A),
          accentColor: Color(0xFF2563EB),
          textColor: Color(0xFF0F172A),
          mutedColor: Color(0xFF64748B),
          borderRadius: 10,
          borderWidth: 1,
          fontFamilyLabel: 'Inter / Editorial',
        ),
      StyleTheme.terminal => const StyleReferoTokens(
          theme: StyleTheme.terminal,
          displayName: 'Terminal (Developer CLI)',
          tagline: 'Oscuro fosforescente, estética consola y monoespaciado.',
          backgroundColor: Color(0xFF05080D),
          surfaceColor: Color(0xFF0A111A),
          borderColor: Color(0xFF10B981),
          primaryColor: Color(0xFF10B981),
          accentColor: Color(0xFF34D399),
          textColor: Color(0xFFD1FAE5),
          mutedColor: Color(0xFF6EE7B7),
          borderRadius: 4,
          borderWidth: 1.4,
          fontFamilyLabel: 'JetBrains Mono',
        ),
      StyleTheme.bento => const StyleReferoTokens(
          theme: StyleTheme.bento,
          displayName: 'Bento (Modular Grid)',
          tagline: 'Celdas modulares redondeadas con cristal oscuro y acentos vivos.',
          backgroundColor: Color(0xFF0B0F19),
          surfaceColor: Color(0xFF131B2E),
          borderColor: Color(0xFF283552),
          primaryColor: Color(0xFF3B82F6),
          accentColor: Color(0xFF10B981),
          textColor: Color(0xFFF8FAFC),
          mutedColor: Color(0xFF94A3B8),
          borderRadius: 18,
          borderWidth: 1.2,
          fontFamilyLabel: 'Space Grotesk + Inter',
        ),
      StyleTheme.brutalist => const StyleReferoTokens(
          theme: StyleTheme.brutalist,
          displayName: 'Brutalist (High-Impact Neo-Brutal)',
          tagline: 'Bordes sólidos marcados, contraste radical y bloques geométricos.',
          backgroundColor: Color(0xFFFEF08A),
          surfaceColor: Color(0xFFFFFFFF),
          borderColor: Color(0xFF000000),
          primaryColor: Color(0xFF000000),
          accentColor: Color(0xFFEF4444),
          textColor: Color(0xFF000000),
          mutedColor: Color(0xFF374151),
          borderRadius: 0,
          borderWidth: 2.5,
          fontFamilyLabel: 'Archivo Black / Mono',
        ),
    };
  }
}

/// Interactive *Styles Refero* theme selector and live mini-site preview.
class ThemePreviewCard extends StatelessWidget {
  const ThemePreviewCard({
    super.key,
    required this.selectedTheme,
    required this.onThemeSelected,
    this.siteTitle = 'Preview Multisitio Astro 5',
  });

  final StyleTheme selectedTheme;
  final ValueChanged<StyleTheme> onThemeSelected;
  final String siteTitle;

  @override
  Widget build(BuildContext context) {
    final StyleReferoTokens tokens = StyleReferoTokens.of(selectedTheme);

    return Card(
      key: const Key('theme_preview_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.palette_outlined, color: AdminColors.accent, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Previsualización Interactiva de Temas (Styles Refero)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                const AdminTagChip(
                  label: 'Extensible para futuros temas',
                  color: AdminColors.primary,
                  icon: Icons.auto_awesome_mosaic_outlined,
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Selecciona un tema visual y previsualiza en tiempo real los tokens CSS (superficie, tipografía, tarjetas BD 0-Tokens y semáforo System 1) que renderizará Astro.',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: StyleTheme.values.map((StyleTheme theme) {
                final StyleReferoTokens itemTokens = StyleReferoTokens.of(theme);
                final bool isSelected = theme == selectedTheme;
                return ChoiceChip(
                  key: Key('theme_chip_${theme.value}'),
                  label: Text(itemTokens.displayName),
                  selected: isSelected,
                  onSelected: (_) => onThemeSelected(theme),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Container(
              key: Key('theme_live_canvas_${selectedTheme.value}'),
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.backgroundColor,
                borderRadius: BorderRadius.circular(tokens.borderRadius == 0 ? 0 : 12),
                border: Border.all(
                  color: tokens.borderColor,
                  width: tokens.borderWidth,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          siteTitle.isEmpty ? 'Sitio Web Público' : siteTitle,
                          style: TextStyle(
                            color: tokens.textColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: tokens.primaryColor,
                          borderRadius: BorderRadius.circular(tokens.borderRadius),
                        ),
                        child: Text(
                          'ES | EN · ${tokens.fontFamilyLabel}',
                          style: TextStyle(
                            color: tokens.backgroundColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tokens.tagline,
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
                          borderRadius: BorderRadius.circular(tokens.borderRadius),
                          border: Border.all(
                            color: tokens.borderColor,
                            width: tokens.borderWidth,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Catálogo Firestore (0 Tokens)',
                              style: TextStyle(
                                color: tokens.textColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tarjetas filtradas instantáneamente sin coste de LLM.',
                              style: TextStyle(color: tokens.mutedColor, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 240,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tokens.surfaceColor,
                          borderRadius: BorderRadius.circular(tokens.borderRadius),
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
                                Icon(Icons.bolt, size: 14, color: tokens.accentColor),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Semáforo System 1 (0 Output)',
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
                              'Score calibrado: 94% Fit · ~80ms',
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
        ),
      ),
    );
  }
}
