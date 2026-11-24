import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';
import '../utils/picked_local_file.dart';
import '../utils/web_file_picker.dart';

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
  final double radius;
  final bool isDark;
  final String fontLabel;

  static DesignThemePresetTokens of(StyleTheme theme) {
    return switch (theme) {
      StyleTheme.minimal => const DesignThemePresetTokens(
          label: 'Minimal',
          subtitle: 'Claro limpio editorial',
          background: Color(0xFFF8FAFC),
          surface: Color(0xFFFFFFFF),
          primary: Color(0xFF0F172A),
          accent: Color(0xFF2563EB),
          text: Color(0xFF0F172A),
          muted: Color(0xFF64748B),
          border: Color(0xFFE2E8F0),
          radius: 8,
          isDark: false,
          fontLabel: 'Inter · Sans',
        ),
      StyleTheme.terminal => const DesignThemePresetTokens(
          label: 'Terminal',
          subtitle: 'Monoespaciado fósforo verde',
          background: Color(0xFF090E0A),
          surface: Color(0xFF111C13),
          primary: Color(0xFF22C55E),
          accent: Color(0xFF86EFAC),
          text: Color(0xFFDCFCE7),
          muted: Color(0xFF86EFAC),
          border: Color(0xFF14532D),
          radius: 4,
          isDark: true,
          fontLabel: 'JetBrains Mono',
        ),
      StyleTheme.bento => const DesignThemePresetTokens(
          label: 'Bento',
          subtitle: 'Tarjetas modulares en grid',
          background: Color(0xFF0B0F19),
          surface: Color(0xFF131B2E),
          primary: Color(0xFF3B82F6),
          accent: Color(0xFF10B981),
          text: Color(0xFFF8FAFC),
          muted: Color(0xFF94A3B8),
          border: Color(0xFF1E293B),
          radius: 16,
          isDark: true,
          fontLabel: 'Plus Jakarta Sans',
        ),
      StyleTheme.brutalist => const DesignThemePresetTokens(
          label: 'Brutalist',
          subtitle: 'Alto contraste geométrico',
          background: Color(0xFFFFFBEB),
          surface: Color(0xFFFFFFFF),
          primary: Color(0xFFEA580C),
          accent: Color(0xFF18181B),
          text: Color(0xFF18181B),
          muted: Color(0xFF52525B),
          border: Color(0xFF18181B),
          radius: 0,
          isDark: false,
          fontLabel: 'Space Grotesk',
        ),
      StyleTheme.obsidian => const DesignThemePresetTokens(
          label: 'Obsidian',
          subtitle: 'Estudio oscuro ejecutivo',
          background: Color(0xFF09090B),
          surface: Color(0xFF18181B),
          primary: Color(0xFF8B5CF6),
          accent: Color(0xFF38BDF8),
          text: Color(0xFFFAFAFA),
          muted: Color(0xFFA1A1AA),
          border: Color(0xFF27272A),
          radius: 12,
          isDark: true,
          fontLabel: 'Inter · Tight',
        ),
      StyleTheme.editorial => const DesignThemePresetTokens(
          label: 'Editorial',
          subtitle: 'Revista serif cálida',
          background: Color(0xFFFAF7F2),
          surface: Color(0xFFFFFFFF),
          primary: Color(0xFFB45309),
          accent: Color(0xFF1E293B),
          text: Color(0xFF1C1917),
          muted: Color(0xFF78716C),
          border: Color(0xFFE7E5E4),
          radius: 6,
          isDark: false,
          fontLabel: 'Georgia · Serif',
        ),
      StyleTheme.swiss => const DesignThemePresetTokens(
          label: 'Swiss',
          subtitle: 'Tipografía suiza de alta precisión',
          background: Color(0xFFFFFFFF),
          surface: Color(0xFFF4F4F5),
          primary: Color(0xFFDC2626),
          accent: Color(0xFF18181B),
          text: Color(0xFF09090B),
          muted: Color(0xFF52525B),
          border: Color(0xFFD4D4D8),
          radius: 2,
          isDark: false,
          fontLabel: 'Helvetica Neue',
        ),
      StyleTheme.nordic => const DesignThemePresetTokens(
          label: 'Nordic',
          subtitle: 'Superficies árticas equilibradas',
          background: Color(0xFFF1F5F9),
          surface: Color(0xFFFFFFFF),
          primary: Color(0xFF0284C7),
          accent: Color(0xFF0D9488),
          text: Color(0xFF0F172A),
          muted: Color(0xFF475569),
          border: Color(0xFFCBD5E1),
          radius: 14,
          isDark: false,
          fontLabel: 'Manrope · Clean',
        ),
    };
  }
}

Color? _tryParseHex(String? raw) {
  if (raw == null) {
    return null;
  }
  final String clean = raw.trim().replaceFirst('#', '');
  if (clean.length == 6 && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) {
    return Color(int.parse('FF$clean', radix: 16));
  }
  return null;
}

/// Interactive design preset selector, live mini-site preview, and DESIGN.md importer.
class ThemePreviewCard extends StatefulWidget {
  const ThemePreviewCard({
    super.key,
    required this.selectedTheme,
    required this.onThemeChanged,
    this.customTokens,
    this.initialDesignMd = '',
    this.onImportDesignMd,
    this.isImporting = false,
  });

  final StyleTheme selectedTheme;
  final ValueChanged<StyleTheme> onThemeChanged;
  final DesignTokens? customTokens;
  final String initialDesignMd;
  final Future<void> Function(String rawMarkdown)? onImportDesignMd;
  final bool isImporting;

  @override
  State<ThemePreviewCard> createState() => _ThemePreviewCardState();
}

class _ThemePreviewCardState extends State<ThemePreviewCard> {
  late final TextEditingController _designCtrl;
  bool _showImporter = false;

  @override
  void initState() {
    super.initState();
    _designCtrl = TextEditingController(text: widget.initialDesignMd);
  }

  @override
  void didUpdateWidget(covariant ThemePreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDesignMd != oldWidget.initialDesignMd &&
        widget.initialDesignMd != _designCtrl.text) {
      _designCtrl.text = widget.initialDesignMd;
    }
  }

  @override
  void dispose() {
    _designCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDesignFile() async {
    final List<PickedLocalFile> files = await pickLocalFiles(
      accept: '.md,.txt,.css',
      multiple: false,
    );
    if (files.isEmpty) {
      return;
    }
    final String content = utf8.decode(files.first.bytes, allowMalformed: true);
    setState(() {
      _designCtrl.text = content;
      _showImporter = true;
    });
    if (widget.onImportDesignMd != null && content.trim().isNotEmpty) {
      await widget.onImportDesignMd!(content);
    }
  }

  @override
  Widget build(BuildContext context) {
    final DesignThemePresetTokens base =
        DesignThemePresetTokens.of(widget.selectedTheme);
    final DesignTokens? ct = widget.customTokens;
    final bool hasCustom = ct != null &&
        ((ct.customDesignMd?.trim().isNotEmpty ?? false) ||
            ct.customCssVars.isNotEmpty);
    final Color bg =
        hasCustom ? (_tryParseHex(ct.backgroundColor) ?? base.background) : base.background;
    final Color surface =
        hasCustom ? (_tryParseHex(ct.surfaceColor) ?? base.surface) : base.surface;
    final Color primary =
        hasCustom ? (_tryParseHex(ct.primaryColor) ?? base.primary) : base.primary;
    final Color accent =
        hasCustom ? (_tryParseHex(ct.accentColor) ?? base.accent) : base.accent;
    final Color text =
        hasCustom ? (_tryParseHex(ct.textColor) ?? base.text) : base.text;
    final Color muted =
        hasCustom ? (_tryParseHex(ct.mutedColor) ?? base.muted) : base.muted;
    final Color border =
        hasCustom ? (_tryParseHex(ct.borderColor) ?? base.border) : base.border;
    final double radius =
        hasCustom ? ct.borderRadiusPx.toDouble().clamp(0, 28) : base.radius;
    final String fontLabel =
        hasCustom ? '${ct.fontHeading} · ${ct.fontBody}' : base.fontLabel;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.palette_outlined,
                    color: AdminColors.accent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sistema de Diseño y Previsualización en Vivo',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (hasCustom ? AdminColors.accent : AdminColors.primary)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    hasCustom
                        ? 'DESIGN.md · ${ct.customCssVars.length} vars'
                        : '${base.label} (${base.fontLabel})',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Elige uno de los 8 presets curados o importa un DESIGN.md / bloque de variables CSS sin consumir tokens de IA.',
              style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: StyleTheme.values.map((StyleTheme theme) {
                final DesignThemePresetTokens t =
                    DesignThemePresetTokens.of(theme);
                final bool selected = widget.selectedTheme == theme;
                return ChoiceChip(
                  key: Key('theme_preset_${theme.value}'),
                  selected: selected,
                  onSelected: (_) => widget.onThemeChanged(theme),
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
              }).toList(),
            ),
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
                                color: primary,
                                borderRadius: BorderRadius.circular(
                                    (radius / 2).clamp(0, 10)),
                              ),
                              child: Text(
                                'Explorar Sitio →',
                                style: TextStyle(
                                  color: base.isDark
                                      ? Colors.white
                                      : Colors.white,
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
            if (widget.onImportDesignMd != null) ...<Widget>[
              const SizedBox(height: 10),
              ExpansionTile(
                key: const Key('design_md_importer_tile'),
                initiallyExpanded: _showImporter,
                onExpansionChanged: (bool open) =>
                    setState(() => _showImporter = open),
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'Importar DESIGN.md o variables CSS (--awb-* / :root) — 0 tokens',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                children: <Widget>[
                  TextField(
                    key: const Key('design_md_textfield'),
                    controller: _designCtrl,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      hintText:
                          ':root { --awb-primary: #3B82F6; --awb-bg: #0B0F19; --awb-radius: 12px; }',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: <Widget>[
                      OutlinedButton.icon(
                        key: const Key('pick_design_md_button'),
                        onPressed: widget.isImporting ? null : _pickDesignFile,
                        icon: const Icon(Icons.upload_file_outlined, size: 16),
                        label: const Text('Cargar .md / .css'),
                      ),
                      FilledButton.icon(
                        key: const Key('apply_design_md_button'),
                        onPressed: widget.isImporting
                            ? null
                            : () => widget.onImportDesignMd!(_designCtrl.text),
                        icon: widget.isImporting
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_fix_high_outlined, size: 16),
                        label: const Text('Aplicar Tokens (0 tokens)'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        ),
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
