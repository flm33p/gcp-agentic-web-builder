import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';
import '../utils/web_iframe_view.dart';

/// Collapsible selector for curated React Bits declarative visual effects with a
/// single live `/preview/fx` iframe stage.
class VisualEffectsSelector extends StatefulWidget {
  const VisualEffectsSelector({
    super.key,
    required this.catalog,
    required this.mode,
    required this.enabledEffectIds,
    required this.themeId,
    required this.previewBaseUrl,
    required this.isDemoMode,
    required this.onModeChanged,
    required this.onEnabledEffectsChanged,
    this.initiallyExpanded = false,
  });

  final List<VisualEffectDescriptor> catalog;
  final VisualEffectsMode mode;
  final List<String> enabledEffectIds;
  final String themeId;
  final String previewBaseUrl;
  final bool isDemoMode;
  final ValueChanged<VisualEffectsMode> onModeChanged;
  final ValueChanged<List<String>> onEnabledEffectsChanged;
  final bool initiallyExpanded;

  @override
  State<VisualEffectsSelector> createState() => _VisualEffectsSelectorState();
}

class _VisualEffectsSelectorState extends State<VisualEffectsSelector> {
  late bool _expanded;
  String? _focusedEffectId;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    if (widget.catalog.isNotEmpty) {
      _focusedEffectId = widget.catalog.first.effectId;
    }
  }

  @override
  void didUpdateWidget(covariant VisualEffectsSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_focusedEffectId == null && widget.catalog.isNotEmpty) {
      _focusedEffectId = widget.catalog.first.effectId;
    }
  }

  String _modeLabel(VisualEffectsMode mode) {
    return switch (mode) {
      VisualEffectsMode.off => 'Desactivado',
      VisualEffectsMode.auto => 'Automático (IA)',
      VisualEffectsMode.custom => 'Selección manual',
    };
  }

  String _categoryLabel(String category) {
    return switch (category) {
      'text' => 'Texto y KPIs',
      'card' => 'Cards y Scroll',
      'background' => 'Fondos ligeros',
      _ => category,
    };
  }

  VisualEffectDescriptor? get _focusedEffect {
    if (widget.catalog.isEmpty) return null;
    for (final VisualEffectDescriptor e in widget.catalog) {
      if (e.effectId == _focusedEffectId) return e;
    }
    return widget.catalog.first;
  }

  void _toggleEffect(String effectId, bool checked) {
    final Set<String> next = Set<String>.from(widget.enabledEffectIds);
    if (checked) {
      next.add(effectId);
    } else {
      next.remove(effectId);
    }
    widget.onEnabledEffectsChanged(next.toList(growable: false));
  }

  @override
  Widget build(BuildContext context) {
    final VisualEffectDescriptor? focused = _focusedEffect;
    final String cleanBase = widget.previewBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final bool canEmbedLiveIframe = !widget.isDemoMode && cleanBase.isNotEmpty && focused != null;

    return Container(
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            key: const Key('visual_effects_toggle_header'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.auto_awesome,
                    size: 17,
                    color: AdminColors.of(context).primarySoft,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Efectos Interactivos (React Bits)',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: widget.mode == VisualEffectsMode.off
                          ? AdminColors.of(context).surfaceTrack
                          : AdminColors.of(context).primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: widget.mode == VisualEffectsMode.off
                            ? AdminColors.of(context).border
                            : AdminColors.of(context).primarySoft.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      widget.mode == VisualEffectsMode.custom
                          ? '${_modeLabel(widget.mode)} (${widget.enabledEffectIds.length})'
                          : _modeLabel(widget.mode),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: AdminColors.of(context).textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...<Widget>[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: VisualEffectsMode.values.map((VisualEffectsMode m) {
                      final bool selected = widget.mode == m;
                      return ChoiceChip(
                        key: Key('fx_mode_${m.value}'),
                        label: Text(_modeLabel(m)),
                        selected: selected,
                        onSelected: (_) => widget.onModeChanged(m),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    switch (widget.mode) {
                      VisualEffectsMode.off =>
                        'El harness no incluirá atributos data-awb-fx/data-awb-bg (HTML estático puro).',
                      VisualEffectsMode.auto =>
                        'La IA elegirá 2–4 efectos complementarios de este catálogo curado.',
                      VisualEffectsMode.custom =>
                        'Marca los efectos exactos que la IA podrá aplicar (pulsa cualquiera para previsualizarlo).',
                    },
                    style: TextStyle(
                      fontSize: 12,
                      color: AdminColors.of(context).textMuted,
                    ),
                  ),
                  if (widget.mode != VisualEffectsMode.off &&
                      widget.catalog.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints constraints) {
                        final bool wide = constraints.maxWidth >= 640;
                        final Widget listPane = _buildCategorizedList();
                        final Widget previewPane = _buildPreviewStage(
                          focused: focused,
                          cleanBase: cleanBase,
                          canEmbedLiveIframe: canEmbedLiveIframe,
                        );
                        if (wide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(flex: 6, child: listPane),
                              const SizedBox(width: 12),
                              Expanded(flex: 5, child: previewPane),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            listPane,
                            const SizedBox(height: 10),
                            previewPane,
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategorizedList() {
    const List<String> categories = <String>['text', 'card', 'background'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final String cat in categories) ...<Widget>[
          if (widget.catalog.any((VisualEffectDescriptor e) => e.category == cat)) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                _categoryLabel(cat),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AdminColors.of(context).textSecondary,
                ),
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.catalog
                  .where((VisualEffectDescriptor e) => e.category == cat)
                  .map((VisualEffectDescriptor eff) {
                final bool isFocused = _focusedEffect?.effectId == eff.effectId;
                final bool isChecked =
                    widget.enabledEffectIds.contains(eff.effectId);
                return InkWell(
                  key: Key('fx_item_${eff.effectId}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _focusedEffectId = eff.effectId),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: isFocused
                          ? AdminColors.of(context).primary.withValues(alpha: 0.16)
                          : AdminColors.of(context).surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isFocused
                            ? AdminColors.of(context).primarySoft
                            : AdminColors.of(context).border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (widget.mode == VisualEffectsMode.custom) ...<Widget>[
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: Checkbox(
                              key: Key('fx_check_${eff.effectId}'),
                              value: isChecked,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              onChanged: (bool? v) =>
                                  _toggleEffect(eff.effectId, v ?? false),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          eff.name,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildPreviewStage({
    required VisualEffectDescriptor? focused,
    required String cleanBase,
    required bool canEmbedLiveIframe,
  }) {
    if (focused == null) {
      return const SizedBox.shrink();
    }
    final String previewUrl =
        '$cleanBase/preview/fx?id=${Uri.encodeQueryComponent(focused.effectId)}&theme=${Uri.encodeQueryComponent(widget.themeId)}';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.play_circle_outline,
                size: 15,
                color: AdminColors.of(context).accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Vista previa en vivo · ${focused.name}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (canEmbedLiveIframe)
            WebIframeView(
              url: previewUrl,
              fallbackTitle: focused.name,
              fallbackSubtitle: focused.descriptionEs,
              height: 175,
            )
          else
            Container(
              height: 150,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdminColors.of(context).background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AdminColors.of(context).borderSubtle),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    focused.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    focused.descriptionEs,
                    style: TextStyle(
                      fontSize: 12,
                      color: AdminColors.of(context).textMuted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${focused.attrName}="${focused.effectId}"',
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: AdminColors.of(context).primarySoft,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Text(
            focused.descriptionEs,
            style: TextStyle(fontSize: 11.5, color: AdminColors.of(context).textMuted),
          ),
        ],
      ),
    );
  }
}
