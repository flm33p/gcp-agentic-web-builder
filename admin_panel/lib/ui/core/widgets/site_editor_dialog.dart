import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/openapi_models.dart';
import '../../../data/repositories/admin_repository.dart';
import '../../features/sites/view_models/sites_view_model.dart';
import '../theme/admin_theme.dart';
import '../utils/picked_local_file.dart';
import '../utils/web_browser_actions.dart';
import '../utils/web_file_picker.dart';
import 'admin_widgets.dart';
import 'catalog_editor_panel.dart';
import 'site_content_editor_dialog.dart';
import 'visual_effects_selector.dart';

/// Opens the unified 6-tab Site Editor (`Iterar con IA`, `Contenido y Código`,
/// `Catálogo`, `Multimedia`, `Versiones`, `SiteSpec`) for a published website.
Future<void> showSiteEditorDialog(
  BuildContext context, {
  required SiteSummary site,
  required SiteSpec initialSpec,
  required SitesViewModel viewModel,
  Future<List<PickedLocalFile>> Function()? pickFilesOverride,
  int initialTabIndex = 0,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) {
      return SiteEditorDialog(
        site: site,
        initialSpec: initialSpec,
        viewModel: viewModel,
        pickFilesOverride: pickFilesOverride,
        initialTabIndex: initialTabIndex,
      );
    },
  );
}

class SiteEditorDialog extends StatefulWidget {
  const SiteEditorDialog({
    super.key,
    required this.site,
    required this.initialSpec,
    required this.viewModel,
    this.pickFilesOverride,
    this.initialTabIndex = 0,
  });

  final SiteSummary site;
  final SiteSpec initialSpec;
  final SitesViewModel viewModel;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;
  final int initialTabIndex;

  @override
  State<SiteEditorDialog> createState() => _SiteEditorDialogState();
}

class _SiteEditorDialogState extends State<SiteEditorDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late SiteSpec _activeSpec;

  // Tab 1: Surgical AI Iteration state
  final TextEditingController _iteratePromptCtrl = TextEditingController();
  final Set<String> _selectedBlockIds = <String>{};
  String? _selectedConnectionId;
  VisualEffectsMode _fxMode = VisualEffectsMode.auto;
  List<String> _fxEnabled = <String>[];
  List<VisualEffectDescriptor> _fxCatalog =
      List<VisualEffectDescriptor>.from(AdminRepository.demoVisualEffectsCatalog);
  String _fxPreviewBaseUrl = '';
  bool _isIterating = false;
  String? _iterateStatusMessage;
  String? _iterateError;
  IterateSitePatchResponse? _lastPatchResult;
  bool _copiedSpecJson = false;

  // Multimedia tab state
  bool _mediaUploading = false;
  String? _mediaBusyAssetId;
  String? _mediaStatusMessage;
  String? _mediaError;

  // Live 0-token React Bits runtime controls
  late String _liveFxSpeed;
  late Set<String> _liveDisabledFx;
  bool _liveFxExpanded = false;
  bool _savingLiveFx = false;

  @override
  void initState() {
    super.initState();
    _activeSpec = widget.initialSpec;
    _liveFxSpeed = widget.initialSpec.visualEffectsSpeed;
    _liveDisabledFx = Set<String>.from(widget.initialSpec.disabledVisualEffects);
    _selectedConnectionId = widget.initialSpec.creationConnectionId ??
        (widget.viewModel.creationConnections.isNotEmpty
            ? widget.viewModel.creationConnections.first.connectionId
            : null);
    _tabController = TabController(
      length: 6,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 5),
    );
    _fxPreviewBaseUrl = widget.viewModel.webEnginePreviewBaseUrl;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bootstrapData();
    });
  }

  Future<void> _bootstrapData() async {
    await Future.wait<void>(<Future<void>>[
      widget.viewModel.loadVersions(widget.site.siteId),
      widget.viewModel.openCatalogEditor(
        widget.site,
        initialSpec: _activeSpec,
      ),
      _loadVisualEffects(),
    ]);
  }

  Future<void> _loadVisualEffects() async {
    final VisualEffectsCatalogResponse resp =
        await widget.viewModel.loadVisualEffectsCatalog();
    if (!mounted) return;
    setState(() {
      if (resp.effects.isNotEmpty) {
        _fxCatalog = resp.effects;
      }
      if (resp.previewBaseUrl.isNotEmpty) {
        _fxPreviewBaseUrl = resp.previewBaseUrl;
      }
    });
  }

  @override
  void dispose() {
    widget.viewModel.closeCatalogEditor(notify: false);
    _tabController.dispose();
    _iteratePromptCtrl.dispose();
    super.dispose();
  }

  List<PageBlockSpec> get _sortedBlocks {
    if (_activeSpec.pages.isEmpty) {
      return const <PageBlockSpec>[];
    }
    final List<PageBlockSpec> list =
        List<PageBlockSpec>.from(_activeSpec.pages.first.blocks);
    list.sort((PageBlockSpec a, PageBlockSpec b) => a.order.compareTo(b.order));
    return list;
  }

  String _blockExcerpt(PageBlockSpec blk) {
    if (blk.kind == PageBlockKind.specialSlot) {
      return 'Slot especial (${blk.slotSectionId ?? blk.component?.componentKind ?? ''})';
    }
    if (blk.kind == PageBlockKind.sandboxIframe) {
      return 'Sandbox interactivo';
    }
    final String defLoc = _activeSpec.defaultLocale.value;
    final String html = blk.htmlI18n[defLoc] ??
        (blk.htmlI18n.isNotEmpty ? blk.htmlI18n.values.first : '');
    final String plain = html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.isEmpty) {
      return 'Bloque HTML vacío';
    }
    return plain.length > 90 ? '${plain.substring(0, 90)}…' : plain;
  }

  Future<void> _runSurgicalIteration() async {
    final String instructions = _iteratePromptCtrl.text.trim();
    if (instructions.isEmpty) {
      setState(() {
        _iterateError = 'Describe los cambios concretos que quieres aplicar.';
      });
      return;
    }
    setState(() {
      _isIterating = true;
      _iterateStatusMessage = 'Iniciando iteración quirúrgica con IA...';
      _iterateError = null;
      _lastPatchResult = null;
    });
    try {
      final IterateSitePatchResponse resp =
          await widget.viewModel.iterateSitePatch(
        widget.site.siteId,
        IterateSitePatchRequest(
          instructions: instructions,
          targetBlockIds: _selectedBlockIds.toList(growable: false),
          visualEffectsMode: _fxMode,
          enabledVisualEffects: _fxEnabled,
          creationConnectionId: _selectedConnectionId,
        ),
        onStatus: (String msg) {
          if (!mounted) return;
          setState(() {
            _iterateStatusMessage = msg;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _activeSpec = resp.siteSpec;
        _lastPatchResult = resp;
        _selectedBlockIds.retainAll(
          _sortedBlocks.map((PageBlockSpec b) => b.blockId).toSet(),
        );
      });
      await widget.viewModel.loadVersions(widget.site.siteId);
      await widget.viewModel.openCatalogEditor(
        widget.site,
        initialSpec: _activeSpec,
        preferredCollection: widget.viewModel.activeCatalogCollection,
      );
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _iterateError = err.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isIterating = false;
          _iterateStatusMessage = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> liveUrls = widget.viewModel.urlsFor(widget.site);
    return Dialog(
      key: Key('site_editor_dialog_${widget.site.siteId}'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1220, maxHeight: 860),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 14, 8),
              child: Row(
                children: <Widget>[
                  Icon(Icons.web_asset, color: AdminColors.of(context).primarySoft),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Editar Web · ${widget.site.siteTitle}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_activeSpec.subdomain} · v${_activeSpec.version} · ${_sortedBlocks.length} bloque(s)',
                          style: TextStyle(
                            fontSize: 12,
                            color: AdminColors.of(context).textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (liveUrls.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () => openExternalUrl(liveUrls.first),
                      icon: const Icon(Icons.open_in_new, size: 15),
                      label: const Text('Abrir web'),
                    ),
                  const SizedBox(width: 8),
                  IconButton(
                    key: const Key('site_editor_close_button'),
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabs: const <Widget>[
                Tab(
                  key: Key('site_editor_tab_ai'),
                  icon: Icon(Icons.auto_fix_high, size: 17),
                  text: '✨ Iterar con IA',
                ),
                Tab(
                  key: Key('site_editor_tab_content'),
                  icon: Icon(Icons.edit_note, size: 17),
                  text: '✏️ Contenido y Código',
                ),
                Tab(
                  key: Key('site_editor_tab_catalog'),
                  icon: Icon(Icons.view_carousel_outlined, size: 17),
                  text: '🗂️ Catálogo',
                ),
                Tab(
                  key: Key('site_editor_tab_media'),
                  icon: Icon(Icons.image_outlined, size: 17),
                  text: '🖼️ Multimedia',
                ),
                Tab(
                  key: Key('site_editor_tab_versions'),
                  icon: Icon(Icons.history, size: 17),
                  text: '🕒 Versiones',
                ),
                Tab(
                  key: Key('site_editor_tab_spec'),
                  icon: Icon(Icons.code, size: 17),
                  text: '</> SiteSpec',
                ),
              ],
            ),
            const Divider(height: 1),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.viewModel,
                builder: (BuildContext context, _) {
                  final List<SiteEditProposal> sitePending =
                      widget.viewModel.pendingProposalsFor(widget.site.siteId);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (sitePending.isNotEmpty)
                        _buildPendingProposalInlineBanner(sitePending.first),
                      Expanded(
                        child: TabBarView(
                          controller: _tabController,
                          children: <Widget>[
                            _buildAiIterateTab(),
                            _buildManualContentTab(),
                            _buildCatalogTab(),
                            _buildMediaTab(),
                            _buildVersionsTab(),
                            _buildSiteSpecTab(),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingProposalInlineBanner(SiteEditProposal proposal) {
    final bool busy = widget.viewModel.isProposalBusy(proposal.proposalId);
    return Container(
      key: const Key('site_editor_pending_proposal_banner'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AdminColors.of(context).warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AdminColors.of(context).warning.withValues(alpha: 0.45),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.rule_folder_outlined,
                  color: AdminColors.of(context).warning,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Propuesta MCP pendiente (${proposal.blockDiffs.length} bloque(s)): ${proposal.summary}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            children: <Widget>[
              FilledButton.tonalIcon(
                key: Key('dialog_approve_proposal_${proposal.proposalId}'),
                onPressed: busy
                    ? null
                    : () async {
                        final ApproveSiteEditProposalResponse? resp =
                            await widget.viewModel
                                .approveProposal(proposal.proposalId);
                        if (resp != null && mounted) {
                          setState(() {
                            _activeSpec = resp.siteSpec;
                          });
                          await widget.viewModel
                              .loadVersions(widget.site.siteId);
                        }
                      },
                icon: const Icon(Icons.check, size: 15),
                label: const Text('Aprobar'),
              ),
              OutlinedButton.icon(
                key: Key('dialog_reject_proposal_${proposal.proposalId}'),
                onPressed: busy
                    ? null
                    : () => widget.viewModel
                        .rejectProposal(proposal.proposalId),
                icon: const Icon(Icons.close, size: 15),
                label: const Text('Rechazar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAiIterateTab() {
    final List<PageBlockSpec> blocks = _sortedBlocks;
    final List<InferenceConnectionItem> conns =
        widget.viewModel.creationConnections;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AdminStatusBanner(
            message:
                'Edición quirúrgica: si no marcas bloques concretos, la IA elegirá automáticamente qué bloque(s) parchear. El resto de la web y tus secciones especiales quedan intactos.',
            color: AdminColors.of(context).primarySoft,
            icon: Icons.shield_outlined,
          ),
          const SizedBox(height: 14),
          const Text(
            '1. Bloques objetivo (opcional)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 6),
          if (blocks.isEmpty)
            Text(
              'Esta web no tiene bloques editables.',
              style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12.5),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: blocks.map((PageBlockSpec blk) {
                final bool isSlot = blk.kind == PageBlockKind.specialSlot;
                final bool selected = _selectedBlockIds.contains(blk.blockId);
                return Tooltip(
                  message: _blockExcerpt(blk),
                  child: FilterChip(
                    key: Key('iterate_block_chip_${blk.blockId}'),
                    avatar: Icon(
                      isSlot
                          ? Icons.lock_outline
                          : blk.kind == PageBlockKind.sandboxIframe
                              ? Icons.web_asset_outlined
                              : Icons.html_outlined,
                      size: 15,
                    ),
                    label: Text(
                      isSlot ? '${blk.blockId} (slot protegido)' : blk.blockId,
                    ),
                    selected: selected,
                    onSelected: isSlot || _isIterating
                        ? null
                        : (bool v) {
                            setState(() {
                              if (v) {
                                _selectedBlockIds.add(blk.blockId);
                              } else {
                                _selectedBlockIds.remove(blk.blockId);
                              }
                            });
                          },
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 16),
          const Text(
            '2. Instrucciones del cambio',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 6),
          TextField(
            key: const Key('iterate_patch_instructions_field'),
            controller: _iteratePromptCtrl,
            maxLines: 4,
            enabled: !_isIterating,
            decoration: const InputDecoration(
              hintText:
                  'Ej: Cambia el título del hero para destacar consultoría Cloud Run, añade una tarjeta de métricas KPI o mejora el contraste del bloque de precios...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          VisualEffectsSelector(
            catalog: _fxCatalog,
            mode: _fxMode,
            enabledEffectIds: _fxEnabled,
            themeId: _activeSpec.designTokens.theme.value,
            previewBaseUrl: _fxPreviewBaseUrl,
            isDemoMode: widget.viewModel.isDemoMode,
            onModeChanged: (VisualEffectsMode m) =>
                setState(() => _fxMode = m),
            onEnabledEffectsChanged: (List<String> ids) =>
                setState(() => _fxEnabled = ids),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (conns.isNotEmpty)
                SizedBox(
                  width: 300,
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    value: conns.any((InferenceConnectionItem c) =>
                            c.connectionId == _selectedConnectionId)
                        ? _selectedConnectionId
                        : conns.first.connectionId,
                    decoration: const InputDecoration(
                      labelText: 'Motor de Creación IA',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: conns
                        .map((InferenceConnectionItem c) =>
                            DropdownMenuItem<String?>(
                              value: c.connectionId,
                              child: Text(
                                '${c.name} (${c.modelName})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: _isIterating
                        ? null
                        : (String? v) =>
                            setState(() => _selectedConnectionId = v),
                  ),
                ),
              FilledButton.icon(
                key: const Key('iterate_patch_submit_button'),
                onPressed: _isIterating ? null : _runSurgicalIteration,
                icon: _isIterating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_fix_high, size: 17),
                label: Text(
                  _isIterating
                      ? 'Aplicando cambios...'
                      : 'Aplicar cambios con IA',
                ),
              ),
            ],
          ),
          if (_isIterating && _iterateStatusMessage != null) ...<Widget>[
            const SizedBox(height: 10),
            AdminStatusBanner(
              key: const Key('iterate_stream_status_banner'),
              message: _iterateStatusMessage!,
              color: AdminColors.of(context).primarySoft,
              icon: Icons.stream,
            ),
          ],
          if (_iterateError != null) ...<Widget>[
            const SizedBox(height: 12),
            AdminStatusBanner(
              message: _iterateError!,
              color: AdminColors.of(context).danger,
              icon: Icons.error_outline,
            ),
          ],
          if (_lastPatchResult != null) ...<Widget>[
            const SizedBox(height: 14),
            Container(
              key: const Key('iterate_patch_result_banner'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AdminColors.of(context).accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AdminColors.of(context).accent.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.check_circle_outline,
                        color: AdminColors.of(context).accent,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Publicada v${_lastPatchResult!.siteSpec.version} (desde v${_lastPatchResult!.previousVersion})',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _tabController.animateTo(3),
                        icon: const Icon(Icons.history, size: 15),
                        label: const Text('Ver Versiones / Rollback'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Modificados: ${_lastPatchResult!.modifiedBlockIds.isEmpty ? "ninguno" : _lastPatchResult!.modifiedBlockIds.join(", ")} · '
                    'Insertados: ${_lastPatchResult!.insertedBlockIds.isEmpty ? "ninguno" : _lastPatchResult!.insertedBlockIds.join(", ")} · '
                    'Eliminados: ${_lastPatchResult!.deletedBlockIds.isEmpty ? "ninguno" : _lastPatchResult!.deletedBlockIds.join(", ")}\n'
                    'Traducción: ${_lastPatchResult!.translatedVia} · Tokens: ${_lastPatchResult!.inputTokens} in / ${_lastPatchResult!.outputTokens} out',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AdminColors.of(context).textSecondary,
                    ),
                  ),
                  if (_lastPatchResult!.warnings.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'Avisos: ${_lastPatchResult!.warnings.join(" | ")}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AdminColors.of(context).warning,
                      ),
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

  List<String> get _detectedSiteFxIds {
    final Set<String> found = <String>{};
    final RegExp attrRe = RegExp(
      r'''data-awb-(?:fx|bg)\s*=\s*["']([a-z0-9-]+)["']''',
      caseSensitive: false,
    );
    for (final PageSpec page in _activeSpec.pages) {
      for (final PageBlockSpec blk in page.blocks) {
        for (final String html in blk.htmlI18n.values) {
          for (final RegExpMatch m in attrRe.allMatches(html)) {
            final String id = (m.group(1) ?? '').trim().toLowerCase();
            if (id.isNotEmpty) found.add(id);
          }
        }
      }
    }
    final List<String> sorted = found.toList()..sort();
    return sorted;
  }

  Future<void> _saveLiveVisualEffects() async {
    setState(() => _savingLiveFx = true);
    try {
      final List<String> disabledList = _liveDisabledFx.toList()..sort();
      final bool ok = await widget.viewModel.updateSiteVisualEffects(
        widget.site,
        speed: _liveFxSpeed,
        disabledEffects: disabledList,
      );
      if (!mounted) return;
      if (ok) {
        setState(() {
          _activeSpec = _activeSpec.copyWith(
            visualEffectsSpeed: _liveFxSpeed,
            disabledVisualEffects: disabledList,
          );
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Efectos React Bits guardados a 0 tokens (velocidad: $_liveFxSpeed, desactivados: ${disabledList.length}).',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _savingLiveFx = false);
      }
    }
  }

  Widget _buildLiveFxControlsCard() {
    final List<String> detected = _detectedSiteFxIds;
    const List<(String, String)> speedOptions = <(String, String)>[
      ('slow', 'Lenta (0.6x)'),
      ('normal', 'Normal (1x)'),
      ('fast', 'Rápida (1.5x)'),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AdminColors.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            key: const Key('site_editor_live_fx_toggle'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _liveFxExpanded = !_liveFxExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.bolt,
                    size: 17,
                    color: AdminColors.of(context).primarySoft,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Efectos React Bits en Vivo (0 tokens)',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  AdminTagChip(
                    label: '${detected.length} detectado(s) · $_liveFxSpeed',
                    color: AdminColors.of(context).accent,
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _liveFxExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: AdminColors.of(context).textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (_liveFxExpanded) ...<Widget>[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Text(
                        'Velocidad global:',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: speedOptions.map(((String, String) opt) {
                            return ChoiceChip(
                              key: Key('site_live_fx_speed_${opt.$1}'),
                              label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                              selected: _liveFxSpeed == opt.$1,
                              onSelected: (_) => setState(() => _liveFxSpeed = opt.$1),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (detected.isEmpty)
                    Text(
                      'Esta web no contiene atributos data-awb-fx / data-awb-bg actualmente.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AdminColors.of(context).textMuted,
                      ),
                    )
                  else ...<Widget>[
                    Text(
                      'Activa o desactiva efectos detectados en esta web sin regenerar HTML:',
                      style: TextStyle(
                        fontSize: 12,
                        color: AdminColors.of(context).textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: detected.map((String fxId) {
                        final bool isActive = !_liveDisabledFx.contains(fxId);
                        return FilterChip(
                          key: Key('site_live_fx_chip_$fxId'),
                          label: Text(fxId, style: const TextStyle(fontSize: 11.5)),
                          selected: isActive,
                          onSelected: (bool nextActive) {
                            setState(() {
                              if (nextActive) {
                                _liveDisabledFx.remove(fxId);
                              } else {
                                _liveDisabledFx.add(fxId);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonalIcon(
                      key: const Key('site_live_fx_save_button'),
                      onPressed: _savingLiveFx ? null : _saveLiveVisualEffects,
                      icon: _savingLiveFx
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined, size: 16),
                      label: Text(
                        _savingLiveFx ? 'Guardando...' : 'Aplicar efectos (0 tokens)',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildManualContentTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildLiveFxControlsCard(),
          Expanded(
            child: SiteContentEditorPane(
              spec: _activeSpec,
              onSave: (UpdateSiteContentRequest req) =>
                  widget.viewModel.updateSiteContent(widget.site.siteId, req),
              onSaved: (UpdateSiteContentResponse resp) {
                if (!mounted) return;
                setState(() {
                  _activeSpec = resp.siteSpec;
                  _liveFxSpeed = resp.siteSpec.visualEffectsSpeed;
                  _liveDisabledFx =
                      Set<String>.from(resp.siteSpec.disabledVisualEffects);
                });
                widget.viewModel.loadVersions(widget.site.siteId);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Guardada v${resp.version} (0 tokens IA).',
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogTab() {
    final SitesViewModel vm = widget.viewModel;
    final List<String> collections = vm.activeCatalogCollections;
    if (collections.isEmpty &&
        _activeSpec.collections.isEmpty &&
        vm.catalogItems.isEmpty &&
        !vm.isLoadingCatalog) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.view_carousel_outlined,
                size: 36,
                color: AdminColors.of(context).textMuted,
              ),
              const SizedBox(height: 10),
              const Text(
                'Este sitio no tiene colecciones de Catálogo configuradas.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'Para añadir una sección de Catálogo, usa "Editar Plan" en la tarjeta del sitio.',
                style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12.5),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (collections.length > 1) ...<Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AdminColors.of(context).surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminColors.of(context).border),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.collections_bookmark_outlined,
                    size: 17,
                    color: AdminColors.of(context).primarySoft,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Colección:',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: collections.map((String col) {
                        final bool selected = col == vm.activeCatalogCollection;
                        final String label = vm.catalogCollectionLabel(col);
                        final String chipText =
                            label != col ? '$label ($col)' : col;
                        return ChoiceChip(
                          key: Key('site_catalog_collection_chip_$col'),
                          label: Text(chipText),
                          selected: selected,
                          onSelected: selected
                              ? null
                              : (_) => vm.selectCatalogCollection(col),
                        );
                      }).toList(),
                    ),
                  ),
                  IconButton(
                    key: const Key('site_catalog_refresh_button'),
                    tooltip: 'Recargar fichas de esta colección',
                    onPressed: vm.isLoadingCatalog
                        ? null
                        : () => vm.selectCatalogCollection(
                              vm.activeCatalogCollection,
                            ),
                    icon: const Icon(Icons.refresh, size: 18),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          CatalogEditorPanel(
            key: ValueKey<String>(
              'catalog_panel_${widget.site.siteId}_${vm.activeCatalogCollection}',
            ),
            panelKey: Key('site_catalog_panel_${widget.site.siteId}'),
            keyPrefix: 'site_catalog_',
            title:
                'Catálogo en Vivo · ${vm.catalogCollectionLabel(vm.activeCatalogCollection)}',
            subtitle:
                'Edita fichas 1 a 1 o enriquece columnas vacías con IA respetando manually_edited.',
            collectionName: vm.activeCatalogCollection,
            items: vm.catalogItems,
            availableMedia: vm.activeCatalogMedia,
            isLoading: vm.isLoadingCatalog,
            isBatchGenerating: vm.isBatchGeneratingCatalog,
            onSaveItem: vm.saveCatalogItem,
            onDeleteItem: vm.deleteCatalogItem,
            onBatchGenerate: vm.batchGenerateCatalog,
            onUploadMediaFile: vm.uploadCatalogMediaFile,
            pickFilesOverride: widget.pickFilesOverride,
          ),
        ],
      ),
    );
  }

  Future<List<PickedLocalFile>> _pickMediaFiles() async {
    if (widget.pickFilesOverride != null) {
      return widget.pickFilesOverride!();
    }
    return pickLocalFiles(
      multiple: false,
      accept:
          'image/*,video/*,application/pdf,.pdf,.png,.jpg,.jpeg,.webp,.gif,.svg,.mp4,.webm,.mov',
    );
  }

  Future<void> _refreshMediaSpec() async {
    final SiteSpec? spec =
        await widget.viewModel.loadSpecForContentEdit(widget.site.siteId);
    if (spec != null && mounted) {
      setState(() => _activeSpec = spec);
    }
  }

  String _mediaAbsoluteUrl(MediaAssetRef asset) {
    final String cdn = asset.cdnUrl;
    if (cdn.startsWith('http://') || cdn.startsWith('https://')) {
      return cdn;
    }
    final String base = _fxPreviewBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return base.isEmpty ? cdn : '$base$cdn';
  }

  String _mediaFileName(MediaAssetRef asset) {
    final String fromPath =
        asset.gcsObjectPath.split('/').where((String p) => p.isNotEmpty).lastOrNull ??
            '';
    return fromPath.isEmpty ? asset.assetId : fromPath;
  }

  String _formatMediaSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  IconData _mediaIcon(String mimeType) {
    if (mimeType.startsWith('image/')) return Icons.image_outlined;
    if (mimeType.startsWith('video/')) return Icons.videocam_outlined;
    if (mimeType == 'application/pdf') return Icons.picture_as_pdf;
    return Icons.attach_file;
  }

  Future<void> _uploadNewMedia() async {
    final List<PickedLocalFile> picked = await _pickMediaFiles();
    if (picked.isEmpty || !mounted) return;
    final PickedLocalFile file = picked.first;
    setState(() {
      _mediaUploading = true;
      _mediaStatusMessage = null;
      _mediaError = null;
    });
    final MediaAssetRef? ref =
        await widget.viewModel.uploadSiteMediaFile(widget.site.siteId, file);
    await _refreshMediaSpec();
    if (!mounted) return;
    setState(() {
      _mediaUploading = false;
      _mediaStatusMessage = ref != null
          ? 'Archivo «${file.name}» subido como ${ref.assetId} y añadido al catálogo.'
          : null;
      _mediaError = ref == null
          ? (widget.viewModel.errorMessage ?? 'No se pudo subir el archivo.')
          : null;
    });
  }

  Future<void> _replaceMedia(MediaAssetRef asset) async {
    final List<PickedLocalFile> picked = await _pickMediaFiles();
    if (picked.isEmpty || !mounted) return;
    final PickedLocalFile file = picked.first;
    setState(() {
      _mediaBusyAssetId = asset.assetId;
      _mediaStatusMessage = null;
      _mediaError = null;
    });
    final MediaAssetRef? ref = await widget.viewModel.replaceSiteMediaFile(
      widget.site.siteId,
      asset.assetId,
      file,
    );
    await _refreshMediaSpec();
    if (!mounted) return;
    setState(() {
      _mediaBusyAssetId = null;
      _mediaStatusMessage = ref != null
          ? '«${file.name}» ha reemplazado al recurso ${asset.assetId} en el mismo enlace.'
          : null;
      _mediaError = ref == null
          ? (widget.viewModel.errorMessage ?? 'No se pudo reemplazar el archivo.')
          : null;
    });
  }

  Future<void> _confirmDeleteMedia(MediaAssetRef asset) async {
    final bool confirmed = await showDialog<bool>(
          context: context,
          builder: (BuildContext ctx) => AlertDialog(
            title: const Text('¿Eliminar este archivo?'),
            content: Text(
              'Se eliminará «${_mediaFileName(asset)}» (${asset.assetId}) del catálogo '
              'multimedia y de Cloud Storage. Si una ficha de catálogo lo referencia, '
              'dejará de mostrar su imagen. Esta acción no se puede deshacer.',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() {
      _mediaBusyAssetId = asset.assetId;
      _mediaStatusMessage = null;
      _mediaError = null;
    });
    final bool deleted = await widget.viewModel
        .deleteSiteMediaAsset(widget.site.siteId, asset.assetId);
    await _refreshMediaSpec();
    if (!mounted) return;
    setState(() {
      _mediaBusyAssetId = null;
      _mediaStatusMessage =
          deleted ? 'Recurso ${asset.assetId} eliminado del catálogo.' : null;
      _mediaError = deleted
          ? null
          : (widget.viewModel.errorMessage ??
              'No se pudo eliminar el archivo (¿sigue referenciado en algún bloque?).');
    });
  }

  Widget _buildMediaTab() {
    final colors = AdminColors.of(context);
    final List<MediaAssetRef> assets = _activeSpec.mediaCatalogue;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Multimedia del sitio',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Imágenes, vídeos y documentos (PDF) subidos a esta web. '
                      'Reemplazar cambia el archivo en el mismo enlace; '
                      'subir añade un recurso nuevo al catálogo.',
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                key: const Key('site_media_upload_button'),
                onPressed: _mediaUploading ? null : _uploadNewMedia,
                icon: _mediaUploading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file, size: 17),
                label: const Text('Subir archivo'),
              ),
            ],
          ),
          if (_mediaStatusMessage != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              _mediaStatusMessage!,
              style: TextStyle(color: colors.primarySoft, fontSize: 12.5),
            ),
          ],
          if (_mediaError != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              _mediaError!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12.5,
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (assets.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.perm_media_outlined,
                      size: 36,
                      color: colors.textMuted,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Este sitio no tiene archivos en el catálogo multimedia.',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sube una imagen o el PDF de tu CV con «Subir archivo»: '
                      'quedará registrado y podrás reemplazarlo cuando quieras.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            )
          else
            for (final MediaAssetRef asset in assets)
              Container(
                key: Key('site_media_tile_${asset.assetId}'),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: colors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.border),
                ),
                child: ListTile(
                  leading: Icon(_mediaIcon(asset.mimeType), color: colors.primarySoft),
                  title: Text(
                    _mediaFileName(asset),
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${asset.mimeType} · ${_formatMediaSize(asset.sizeBytes)} · ${asset.assetId}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      IconButton(
                        key: Key('site_media_open_${asset.assetId}'),
                        tooltip: 'Abrir archivo',
                        onPressed: _mediaBusyAssetId == asset.assetId
                            ? null
                            : () => openExternalUrl(_mediaAbsoluteUrl(asset)),
                        icon: const Icon(Icons.open_in_new, size: 18),
                      ),
                      IconButton(
                        key: Key('site_media_replace_${asset.assetId}'),
                        tooltip: 'Reemplazar archivo (mismo enlace)',
                        onPressed: _mediaBusyAssetId == asset.assetId
                            ? null
                            : () => _replaceMedia(asset),
                        icon: _mediaBusyAssetId == asset.assetId
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.swap_horiz, size: 18),
                      ),
                      IconButton(
                        key: Key('site_media_delete_${asset.assetId}'),
                        tooltip: 'Eliminar archivo',
                        onPressed: _mediaBusyAssetId == asset.assetId
                            ? null
                            : () => _confirmDeleteMedia(asset),
                        icon: const Icon(Icons.delete_outline, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildVersionsTab() {
    final SitesViewModel vm = widget.viewModel;
    final ListSiteVersionsResponse? list = vm.inspectedVersions;
    if (vm.isLoadingVersions && list == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (list == null || list.versions.isEmpty) {
      return Center(
        child: Text(
          'No hay snapshots guardados todavía.',
          style: TextStyle(color: AdminColors.of(context).textMuted),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: list.versions.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (BuildContext context, int idx) {
        final SiteVersionSummary ver = list.versions[idx];
        final bool busy = vm.isSiteBusy(list.siteId);
        return ListTile(
          key: Key('site_version_${list.siteId}_v${ver.version}'),
          leading: CircleAvatar(
            radius: 15,
            backgroundColor: ver.isActive
                ? AdminColors.of(context).accent.withValues(alpha: 0.2)
                : AdminColors.of(context).surfaceElevated,
            child: Text(
              'v${ver.version}',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
          title: Text(
            ver.changeSummary.isEmpty ? ver.specId : ver.changeSummary,
            style: const TextStyle(fontSize: 13.5),
          ),
          subtitle: Text(
            '${ver.status.value} · ${ver.publishedAt.toIso8601String()}',
            style: TextStyle(fontSize: 11.5, color: AdminColors.of(context).textMuted),
          ),
          trailing: ver.isActive
              ? const Chip(
                  label: Text('Activa', style: TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                )
              : OutlinedButton(
                  key: Key('restore_version_${list.siteId}_v${ver.version}'),
                  onPressed: busy
                      ? null
                      : () async {
                          final SiteSpec? restored = await vm.restoreVersion(
                            list.siteId,
                            ver.version,
                          );
                          if (restored != null && mounted) {
                            setState(() {
                              _activeSpec = restored;
                            });
                            await vm.openCatalogEditor(
                              widget.site,
                              initialSpec: restored,
                              preferredCollection: vm.activeCatalogCollection,
                            );
                          }
                        },
                  child: const Text('Restaurar (0 tokens)'),
                ),
        );
      },
    );
  }

  Widget _buildSiteSpecTab() {
    final String prettyJson =
        const JsonEncoder.withIndent('  ').convert(_activeSpec.toJson());
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'SiteSpec JSON · ${_activeSpec.specId} (v${_activeSpec.version})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('copy_sitespec_json_button'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: prettyJson));
                  if (!mounted) return;
                  setState(() => _copiedSpecJson = true);
                },
                icon: Icon(
                  _copiedSpecJson ? Icons.check : Icons.copy,
                  size: 15,
                ),
                label: Text(_copiedSpecJson ? 'Copiado' : 'Copiar JSON'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdminColors.of(context).background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AdminColors.of(context).border),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  prettyJson,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
