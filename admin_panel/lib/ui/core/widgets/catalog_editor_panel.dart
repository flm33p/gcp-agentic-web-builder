import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../../../data/repositories/admin_repository.dart';
import '../../../domain/use_cases/plan_and_build_use_case.dart';
import '../theme/admin_theme.dart';
import '../utils/picked_local_file.dart';
import '../utils/web_file_picker.dart';
import 'admin_widgets.dart';

/// Individual Catalog Item Editor + Batch Column AI Generation panel,
/// shared between `Revisar Planes` and live site editing in `Mis Sitios Web`.
class CatalogEditorPanel extends StatefulWidget {
  const CatalogEditorPanel({
    super.key,
    this.panelKey,
    this.keyPrefix = '',
    required this.title,
    required this.subtitle,
    required this.collectionName,
    required this.items,
    this.availableMedia = const <MediaAssetRef>[],
    this.isLoading = false,
    this.isBatchGenerating = false,
    required this.onSaveItem,
    required this.onDeleteItem,
    required this.onBatchGenerate,
    this.onUploadMediaFile,
    this.pickFilesOverride,
    this.headerTrailing,
  });

  final Key? panelKey;
  final String keyPrefix;
  final String title;
  final String subtitle;
  final String collectionName;
  final List<CatalogItem> items;
  final List<MediaAssetRef> availableMedia;
  final bool isLoading;
  final bool isBatchGenerating;
  final Future<bool> Function(
    UpsertCatalogItemRequest request, {
    String? existingItemId,
  }) onSaveItem;
  final Future<bool> Function(String itemId) onDeleteItem;
  final Future<CatalogBatchGenerateResponse?> Function(
    CatalogBatchGenerateRequest request,
  ) onBatchGenerate;
  final Future<MediaAssetRef?> Function(PickedLocalFile file)? onUploadMediaFile;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;
  final Widget? headerTrailing;

  @override
  State<CatalogEditorPanel> createState() => _CatalogEditorPanelState();
}

class _CatalogEditorPanelState extends State<CatalogEditorPanel> {
  static const List<CatalogGeneratableField> _batchUiColumns =
      <CatalogGeneratableField>[
    CatalogGeneratableField.title,
    CatalogGeneratableField.category,
    CatalogGeneratableField.summary,
    CatalogGeneratableField.description,
    CatalogGeneratableField.tags,
    CatalogGeneratableField.url,
  ];

  final Set<CatalogGeneratableField> _selectedColumns = <CatalogGeneratableField>{
    CatalogGeneratableField.category,
    CatalogGeneratableField.summary,
    CatalogGeneratableField.tags,
  };
  bool _onlyEmptyFields = true;
  bool _allowNewItems = false;
  int _newItemsCount = 3;
  bool _applyingPreview = false;
  bool _batchSectionExpanded = false;
  final TextEditingController _allowedCategoriesController =
      TextEditingController();
  final TextEditingController _allowedTagsController = TextEditingController();
  final TextEditingController _batchInstructionsController =
      TextEditingController();
  CatalogBatchGenerateResponse? _lastBatchResult;
  String? _localError;
  String? _localInfo;

  @override
  void dispose() {
    _allowedCategoriesController.dispose();
    _allowedTagsController.dispose();
    _batchInstructionsController.dispose();
    super.dispose();
  }

  String _columnLabel(CatalogGeneratableField field) {
    return switch (field) {
      CatalogGeneratableField.title => 'Título',
      CatalogGeneratableField.category => 'Categoría',
      CatalogGeneratableField.summary => 'Resumen',
      CatalogGeneratableField.description => 'Descripción',
      CatalogGeneratableField.tags => 'Etiquetas',
      CatalogGeneratableField.url => 'URL',
      CatalogGeneratableField.attributes => 'Atributos',
    };
  }

  bool _isFieldEmpty(CatalogItem item, CatalogGeneratableField field) {
    return switch (field) {
      CatalogGeneratableField.title =>
        item.title == null || item.title!.trim().isEmpty,
      CatalogGeneratableField.category =>
        item.category == null || item.category!.trim().isEmpty,
      CatalogGeneratableField.summary =>
        item.summary == null || item.summary!.trim().isEmpty,
      CatalogGeneratableField.description =>
        item.description == null || item.description!.trim().isEmpty,
      CatalogGeneratableField.url =>
        item.url == null || item.url!.trim().isEmpty,
      CatalogGeneratableField.tags =>
        !item.tags.any((String t) => t.trim().isNotEmpty),
      CatalogGeneratableField.attributes => item.attributes.isEmpty,
    };
  }

  int _eligibleItemCount() {
    if (_selectedColumns.isEmpty) {
      return 0;
    }
    if (!_onlyEmptyFields) {
      return widget.items.length;
    }
    return widget.items
        .where(
          (CatalogItem item) => _selectedColumns.any(
            (CatalogGeneratableField col) => _isFieldEmpty(item, col),
          ),
        )
        .length;
  }

  Future<void> _openItemDialog({CatalogItem? existing}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) {
        return _CatalogItemEditorDialog(
          collectionName: widget.collectionName,
          existing: existing,
          availableMedia: widget.availableMedia,
          onUploadMediaFile: widget.onUploadMediaFile,
          pickFilesOverride: widget.pickFilesOverride,
          onSave: (UpsertCatalogItemRequest req) =>
              widget.onSaveItem(req, existingItemId: existing?.itemId),
        );
      },
    );
  }

  Future<void> _runBatchAi() async {
    if (_selectedColumns.isEmpty) {
      setState(() {
        _localError = 'Marca al menos una columna para generar en lote.';
        _localInfo = null;
      });
      return;
    }
    if (widget.items.isEmpty && !_allowNewItems) {
      setState(() {
        _localError =
            'Añade al menos una ficha o activa "Permitir añadir nuevas fichas con IA".';
        _localInfo = null;
      });
      return;
    }
    setState(() {
      _localError = null;
      _localInfo = null;
    });

    final List<String> allowedCategories = _allowedCategoriesController.text
        .split(',')
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    final List<String> allowedTags = _allowedTagsController.text
        .split(',')
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    final CatalogBatchGenerateResponse? previewResp =
        await widget.onBatchGenerate(
      CatalogBatchGenerateRequest(
        collectionName: widget.collectionName,
        targetColumns: _selectedColumns.toList(),
        onlyEmptyFields: _onlyEmptyFields,
        allowNewItems: _allowNewItems,
        newItemsCount: _newItemsCount,
        allowedCategories: allowedCategories,
        allowedTags: allowedTags,
        instructions: _batchInstructionsController.text.trim(),
        dryRun: true,
      ),
    );
    if (previewResp == null || !mounted) {
      return;
    }
    if (previewResp.changes.isEmpty && previewResp.createdItems.isEmpty) {
      setState(() {
        _lastBatchResult = previewResp;
        _localInfo =
            'No hay cambios pendientes para los campos seleccionados (revisa "Solo rellenar campos vacíos" si quieres regenerar existentes).';
      });
      return;
    }

    final Set<String>? confirmedItemIds = await showDialog<Set<String>>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext _) {
        return _CatalogBatchPreviewDialog(
          response: previewResp,
          columnLabel: _columnLabel,
        );
      },
    );
    if (confirmedItemIds == null || confirmedItemIds.isEmpty || !mounted) {
      return;
    }

    setState(() => _applyingPreview = true);
    int updatedCount = 0;
    int createdCount = 0;
    try {
      for (final CatalogItem updated in previewResp.updatedItems) {
        if (!confirmedItemIds.contains(updated.itemId)) {
          continue;
        }
        final bool ok = await widget.onSaveItem(
          UpsertCatalogItemRequest(
            collectionName: widget.collectionName,
            title: updated.title,
            category: updated.category,
            summary: updated.summary,
            description: updated.description,
            url: updated.url,
            tags: List<String>.from(updated.tags),
            mediaAssetIds: List<String>.from(updated.mediaAssetIds),
            attributes: Map<String, dynamic>.from(updated.attributes),
            translations: Map<String, dynamic>.from(updated.translations),
            manuallyEdited: false,
          ),
          existingItemId: updated.itemId,
        );
        if (ok) {
          updatedCount += 1;
        }
      }
      for (final CatalogItem created in previewResp.createdItems) {
        if (!confirmedItemIds.contains(created.itemId)) {
          continue;
        }
        final bool ok = await widget.onSaveItem(
          UpsertCatalogItemRequest(
            collectionName: widget.collectionName,
            title: created.title,
            category: created.category,
            summary: created.summary,
            description: created.description,
            url: created.url,
            tags: List<String>.from(created.tags),
            mediaAssetIds: List<String>.from(created.mediaAssetIds),
            attributes: Map<String, dynamic>.from(created.attributes),
            translations: Map<String, dynamic>.from(created.translations),
            manuallyEdited: false,
          ),
          existingItemId: null,
        );
        if (ok) {
          createdCount += 1;
        }
      }
      if (mounted) {
        setState(() {
          _lastBatchResult = previewResp;
          _localInfo = createdCount > 0 && updatedCount > 0
              ? 'Se actualizaron $updatedCount fichas y se añadieron $createdCount fichas nuevas.'
              : (createdCount > 0
                  ? 'Se añadieron $createdCount de ${previewResp.createdItems.length} fichas nuevas propuestas.'
                  : 'Se aplicaron cambios a $updatedCount de ${previewResp.updatedItems.length} fichas.');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _applyingPreview = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final int eligibleCount = _eligibleItemCount();
    final String columnsSummary = _selectedColumns.isEmpty
        ? 'ninguna'
        : _selectedColumns.map(_columnLabel).join(', ');
    final bool busy = widget.isBatchGenerating || _applyingPreview;

    return AdminSectionCard(
      key: widget.panelKey,
      title: widget.title,
      subtitle: widget.subtitle,
      countBadge: '${widget.items.length}',
      icon: Icons.view_list_outlined,
      iconColor: AdminColors.of(context).accent,
      headerTrailing: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          FilledButton.icon(
            key: Key('${widget.keyPrefix}catalog_add_item_button'),
            onPressed: widget.isLoading ? null : () => _openItemDialog(),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Nueva Ficha'),
          ),
          if (widget.headerTrailing != null) widget.headerTrailing!,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.isLoading && widget.items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (widget.items.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AdminColors.of(context).surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminColors.of(context).borderSubtle),
              ),
              child: Text(
                'Aún no hay fichas en este catálogo. Pulsa "Nueva Ficha" para añadir tus proyectos o elementos con título, categoría, etiquetas y multimedia.',
                style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12.5),
              ),
            )
          else
            ...widget.items.map((CatalogItem item) {
              final String headline = (item.title?.trim().isNotEmpty ?? false)
                  ? item.title!.trim()
                  : ((item.summary?.trim().isNotEmpty ?? false)
                      ? item.summary!.trim()
                      : (item.mediaAssetIds.isNotEmpty
                          ? 'Multimedia (${item.mediaAssetIds.join(", ")})'
                          : item.itemId));
              return Container(
                key: Key('${widget.keyPrefix}catalog_item_card_${item.itemId}'),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AdminColors.of(context).surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AdminColors.of(context).border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Text(
                                headline,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              if (item.category != null &&
                                  item.category!.trim().isNotEmpty)
                                AdminTagChip(
                                  label: item.category!.trim(),
                                  color: AdminColors.of(context).primarySoft,
                                  icon: Icons.folder_outlined,
                                ),
                              if (item.manuallyEdited)
                                AdminTagChip(
                                  label: 'Editado manual',
                                  color: AdminColors.of(context).textSecondary,
                                ),
                              if (item.translations['en'] is Map &&
                                  (item.translations['en'] as Map).isNotEmpty)
                                AdminTagChip(
                                  label: 'EN',
                                  color: AdminColors.of(context).primarySoft,
                                  icon: Icons.translate,
                                ),
                              if (item.mediaAssetIds.isNotEmpty)
                                AdminTagChip(
                                  label: '${item.mediaAssetIds.length} media',
                                  color: AdminColors.of(context).accent,
                                  icon: Icons.perm_media_outlined,
                                ),
                            ],
                          ),
                        ),
                        OutlinedButton.icon(
                          key: Key('${widget.keyPrefix}catalog_edit_item_${item.itemId}'),
                          onPressed: () => _openItemDialog(existing: item),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: const Text('Editar'),
                        ),
                        const SizedBox(width: 6),
                        AdminDangerIconButton(
                          key: Key('${widget.keyPrefix}catalog_delete_item_${item.itemId}'),
                          tooltip: 'Eliminar ficha',
                          onPressed: () => widget.onDeleteItem(item.itemId),
                        ),
                      ],
                    ),
                    if (item.summary != null &&
                        item.summary!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        item.summary!,
                        style: TextStyle(
                          color: AdminColors.of(context).textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    if (item.url != null && item.url!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        item.url!,
                        style: TextStyle(
                          color: AdminColors.of(context).accent,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (item.tags.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: item.tags
                            .map(
                              (String tag) => AdminTagChip(
                                label: tag,
                                color: AdminColors.of(context).textSecondary,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              );
            }),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: AdminColors.of(context).surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.of(context).border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                InkWell(
                  key: Key('${widget.keyPrefix}catalog_batch_toggle'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(
                    () => _batchSectionExpanded = !_batchSectionExpanded,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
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
                            'Generación IA en Lote por Columna',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        AdminTagChip(
                          label: '${_selectedColumns.length} col(s)',
                          color: AdminColors.of(context).accent,
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          _batchSectionExpanded
                              ? Icons.expand_less
                              : Icons.expand_more,
                          size: 19,
                          color: AdminColors.of(context).textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_batchSectionExpanded) ...<Widget>[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Selecciona las columnas que quieres completar con IA y previsualiza exactamente qué fichas y campos cambiarán antes de guardarlos.',
                          style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12),
                        ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _batchUiColumns.map((CatalogGeneratableField field) {
                    final bool selected = _selectedColumns.contains(field);
                    return FilterChip(
                      key: Key('${widget.keyPrefix}catalog_batch_col_${field.value}'),
                      label: Text(_columnLabel(field)),
                      selected: selected,
                      onSelected: (bool val) {
                        setState(() {
                          if (val) {
                            _selectedColumns.add(field);
                          } else {
                            _selectedColumns.remove(field);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: <Widget>[
                      SwitchListTile(
                        key: Key('${widget.keyPrefix}catalog_batch_only_empty'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'Solo rellenar campos vacíos (proteger texto manual)',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        value: _onlyEmptyFields,
                        onChanged: (bool val) =>
                            setState(() => _onlyEmptyFields = val),
                      ),
                      SwitchListTile(
                        key: Key(
                            '${widget.keyPrefix}catalog_batch_allow_new_items'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'Permitir añadir nuevas fichas con IA',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        subtitle: Text(
                          'Propone nuevas fichas sin duplicar las existentes (se revisan en la previsualización antes de guardar).',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AdminColors.of(context).textMuted,
                          ),
                        ),
                        value: _allowNewItems,
                        onChanged: (bool val) =>
                            setState(() => _allowNewItems = val),
                      ),
                      if (_allowNewItems)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 4),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  'Máx. fichas nuevas a proponer',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AdminColors.of(context).textSecondary,
                                  ),
                                ),
                              ),
                              IconButton(
                                key: Key(
                                    '${widget.keyPrefix}catalog_batch_new_items_dec'),
                                tooltip: 'Reducir cantidad',
                                iconSize: 18,
                                onPressed: _newItemsCount <= 1
                                    ? null
                                    : () => setState(
                                        () => _newItemsCount -= 1,
                                      ),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              Text(
                                '$_newItemsCount',
                                key: Key(
                                    '${widget.keyPrefix}catalog_batch_new_items_count'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              IconButton(
                                key: Key(
                                    '${widget.keyPrefix}catalog_batch_new_items_inc'),
                                tooltip: 'Aumentar cantidad',
                                iconSize: 18,
                                onPressed: _newItemsCount >= 20
                                    ? null
                                    : () => setState(
                                        () => _newItemsCount += 1,
                                      ),
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        key: Key(
                            '${widget.keyPrefix}catalog_batch_allowed_categories'),
                        controller: _allowedCategoriesController,
                        decoration: const InputDecoration(
                          labelText: 'Categorías permitidas (opcional, coma)',
                          hintText: 'En desarrollo, Completado, Investigación',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: Key('${widget.keyPrefix}catalog_batch_allowed_tags'),
                        controller: _allowedTagsController,
                        decoration: const InputDecoration(
                          labelText: 'Etiquetas cerradas System 1 (opcional, coma)',
                          hintText: 'Flutter, Python, IA',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AdminExpandableTextField(
                  fieldKey: Key('${widget.keyPrefix}catalog_batch_instructions'),
                  controller: _batchInstructionsController,
                  labelText: 'Instrucciones para el lote IA (opcional)',
                  hintText:
                      'ej. Redacta resúmenes concisos orientados a producto, extrae stack técnico de las capturas...',
                  minLines: 2,
                  maxLines: 5,
                ),
                const SizedBox(height: 10),
                AdminStatusBanner(
                  key: Key('${widget.keyPrefix}catalog_batch_summary_banner'),
                  message: widget.items.isEmpty && !_allowNewItems
                      ? 'Añade al menos 1 ficha o activa "Permitir añadir nuevas fichas con IA" para ejecutar el lote.'
                      : 'Vista previa de alcance: se procesarán $eligibleCount de ${widget.items.length} fichas existentes'
                          '${_allowNewItems ? " + hasta $_newItemsCount fichas nuevas" : ""}'
                          ' · Columnas: $columnsSummary (${_onlyEmptyFields ? "solo campos vacíos" : "sobrescribir seleccionadas"}).',
                  color: (eligibleCount > 0 || _allowNewItems)
                      ? AdminColors.of(context).primarySoft
                      : AdminColors.of(context).textMuted,
                  icon: Icons.info_outline,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    FilledButton.tonalIcon(
                      key: Key('${widget.keyPrefix}catalog_batch_generate_button'),
                      onPressed: busy ? null : _runBatchAi,
                      icon: busy
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.preview_outlined, size: 17),
                      label: Text(
                        busy
                            ? 'Procesando vista previa...'
                            : 'Previsualizar cambios con IA',
                      ),
                    ),
                    if (_lastBatchResult != null)
                      AdminTagChip(
                        label: _lastBatchResult!.itemsCreated > 0
                            ? '${_lastBatchResult!.itemsProcessed} procesadas · ${_lastBatchResult!.itemsCreated} nuevas · ${_lastBatchResult!.changes.length} cambios'
                            : '${_lastBatchResult!.itemsProcessed} analizadas · ${_lastBatchResult!.changes.length} cambios',
                        color: AdminColors.of(context).accent,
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
          if (_localError != null) ...<Widget>[
            const SizedBox(height: 10),
            AdminStatusBanner(
              message: _localError!,
              color: AdminColors.of(context).danger,
              icon: Icons.error_outline,
            ),
          ],
          if (_localInfo != null) ...<Widget>[
            const SizedBox(height: 10),
            AdminStatusBanner(
              message: _localInfo!,
              color: AdminColors.of(context).accent,
              icon: Icons.check_circle_outline,
            ),
          ],
        ],
      ),
    );
  }
}

class _CatalogItemEditorDialog extends StatefulWidget {
  const _CatalogItemEditorDialog({
    required this.collectionName,
    this.existing,
    required this.availableMedia,
    this.onUploadMediaFile,
    this.pickFilesOverride,
    required this.onSave,
  });

  final String collectionName;
  final CatalogItem? existing;
  final List<MediaAssetRef> availableMedia;
  final Future<MediaAssetRef?> Function(PickedLocalFile file)? onUploadMediaFile;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;
  final Future<bool> Function(UpsertCatalogItemRequest request) onSave;

  @override
  State<_CatalogItemEditorDialog> createState() =>
      _CatalogItemEditorDialogState();
}

class _CatalogItemEditorDialogState extends State<_CatalogItemEditorDialog> {
  String _editLocale = 'es';
  late final TextEditingController _titleController;
  late final TextEditingController _categoryController;
  late final TextEditingController _summaryController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _urlController;
  final TextEditingController _tagInputController = TextEditingController();

  late final TextEditingController _enTitleController;
  late final TextEditingController _enCategoryController;
  late final TextEditingController _enSummaryController;
  late final TextEditingController _enDescriptionController;
  final TextEditingController _enTagInputController = TextEditingController();

  late final List<String> _tags;
  late final List<String> _enTags;
  late final List<String> _mediaAssetIds;
  late final Map<String, dynamic> _attributes;
  late final Map<String, dynamic> _otherTranslations;

  bool _uploadingMedia = false;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final CatalogItem? ex = widget.existing;
    _titleController = TextEditingController(text: ex?.title ?? '');
    _categoryController = TextEditingController(text: ex?.category ?? '');
    _summaryController = TextEditingController(text: ex?.summary ?? '');
    _descriptionController = TextEditingController(text: ex?.description ?? '');
    _urlController = TextEditingController(text: ex?.url ?? '');
    _tags = List<String>.from(ex?.tags ?? const <String>[]);
    _mediaAssetIds = List<String>.from(ex?.mediaAssetIds ?? const <String>[]);
    _attributes = Map<String, dynamic>.from(
      ex?.attributes ?? const <String, dynamic>{},
    );

    final Map<String, dynamic> rawTranslations = Map<String, dynamic>.from(
      ex?.translations ?? const <String, dynamic>{},
    );
    final Map<String, dynamic> enMap = rawTranslations['en'] is Map
        ? Map<String, dynamic>.from(rawTranslations['en'] as Map<dynamic, dynamic>)
        : <String, dynamic>{};
    rawTranslations.remove('en');
    _otherTranslations = rawTranslations;

    _enTitleController = TextEditingController(
      text: (enMap['title'] ?? '').toString(),
    );
    _enCategoryController = TextEditingController(
      text: (enMap['category'] ?? '').toString(),
    );
    _enSummaryController = TextEditingController(
      text: (enMap['summary'] ?? '').toString(),
    );
    _enDescriptionController = TextEditingController(
      text: (enMap['description'] ?? '').toString(),
    );
    final Object? rawEnTags = enMap['tags'];
    _enTags = rawEnTags is List
        ? rawEnTags
            .map((Object? e) => (e ?? '').toString().trim())
            .where((String s) => s.isNotEmpty)
            .toList()
        : <String>[];
  }

  @override
  void dispose() {
    _titleController.dispose();
    _categoryController.dispose();
    _summaryController.dispose();
    _descriptionController.dispose();
    _urlController.dispose();
    _tagInputController.dispose();
    _enTitleController.dispose();
    _enCategoryController.dispose();
    _enSummaryController.dispose();
    _enDescriptionController.dispose();
    _enTagInputController.dispose();
    super.dispose();
  }

  bool get _hasAtLeastOneField =>
      AdminRepository.hasCatalogItemContent(
        title: _titleController.text,
        category: _categoryController.text,
        summary: _summaryController.text,
        description: _descriptionController.text,
        url: _urlController.text,
        tags: _tags,
        mediaAssetIds: _mediaAssetIds,
        attributes: _attributes,
      ) ||
      _enTitleController.text.trim().isNotEmpty ||
      _enSummaryController.text.trim().isNotEmpty ||
      _enDescriptionController.text.trim().isNotEmpty ||
      _enCategoryController.text.trim().isNotEmpty ||
      _enTags.isNotEmpty;

  Future<void> _uploadDirectMedia() async {
    if (widget.onUploadMediaFile == null) {
      return;
    }
    final Future<List<PickedLocalFile>> Function() picker =
        widget.pickFilesOverride ??
            () => pickLocalFiles(
                  accept:
                      '.png,.jpg,.jpeg,.webp,.gif,.mp4,.webm,.mov,image/*,video/*',
                  multiple: true,
                );
    final List<PickedLocalFile> files = await picker();
    if (files.isEmpty) {
      return;
    }
    setState(() {
      _uploadingMedia = true;
      _errorMessage = null;
    });
    try {
      for (final PickedLocalFile file in files) {
        final String mime = file.mimeType.trim().isNotEmpty
            ? file.mimeType.trim()
            : PlanAndBuildUseCase.inferMediaMimeType(file.name);
        final MediaAssetRef? uploaded = await widget.onUploadMediaFile!(
          PickedLocalFile(
            name: file.name,
            mimeType: mime,
            bytes: file.bytes,
          ),
        );
        if (uploaded != null && !_mediaAssetIds.contains(uploaded.assetId)) {
          _mediaAssetIds.add(uploaded.assetId);
        }
      }
    } catch (err) {
      _errorMessage = err.toString();
    } finally {
      if (mounted) {
        setState(() => _uploadingMedia = false);
      }
    }
  }

  void _addTag() {
    final TextEditingController ctrl =
        _editLocale == 'en' ? _enTagInputController : _tagInputController;
    final List<String> list = _editLocale == 'en' ? _enTags : _tags;
    final String clean = ctrl.text.trim();
    if (clean.isNotEmpty && !list.contains(clean)) {
      setState(() {
        list.add(clean);
        ctrl.clear();
        _errorMessage = null;
      });
    }
  }

  Future<void> _submit() async {
    if (!_hasAtLeastOneField) {
      setState(() {
        _errorMessage =
            'Todos los campos son opcionales, pero debes rellenar al menos 1 campo (foto/vídeo, título, categoría, resumen, descripción, tag o URL).';
      });
      return;
    }
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final String? cleanTitle = _titleController.text.trim().isEmpty
          ? null
          : _titleController.text.trim();
      final String? cleanCategory = _categoryController.text.trim().isEmpty
          ? null
          : _categoryController.text.trim();
      final String? cleanSummary = _summaryController.text.trim().isEmpty
          ? null
          : _summaryController.text.trim();
      final String? cleanDesc = _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim();
      final String? cleanUrl = _urlController.text.trim().isEmpty
          ? null
          : _urlController.text.trim();

      final Map<String, dynamic> translations =
          Map<String, dynamic>.from(_otherTranslations);
      final Map<String, dynamic> enPayload = <String, dynamic>{};
      if (_enTitleController.text.trim().isNotEmpty) {
        enPayload['title'] = _enTitleController.text.trim();
      }
      if (_enCategoryController.text.trim().isNotEmpty) {
        enPayload['category'] = _enCategoryController.text.trim();
      }
      if (_enSummaryController.text.trim().isNotEmpty) {
        enPayload['summary'] = _enSummaryController.text.trim();
      }
      if (_enDescriptionController.text.trim().isNotEmpty) {
        enPayload['description'] = _enDescriptionController.text.trim();
      }
      if (_enTags.isNotEmpty) {
        enPayload['tags'] = List<String>.from(_enTags);
      }
      if (enPayload.isNotEmpty) {
        translations['en'] = enPayload;
      }

      final bool ok = await widget.onSave(
        UpsertCatalogItemRequest(
          collectionName: widget.collectionName,
          title: cleanTitle,
          category: cleanCategory,
          summary: cleanSummary,
          description: cleanDesc,
          url: cleanUrl,
          tags: List<String>.from(_tags),
          mediaAssetIds: List<String>.from(_mediaAssetIds),
          attributes: Map<String, dynamic>.from(_attributes),
          translations: translations,
          manuallyEdited: true,
        ),
      );
      if (ok && mounted) {
        Navigator.of(context).pop();
      }
    } catch (err) {
      if (mounted) {
        setState(() => _errorMessage = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isEn = _editLocale == 'en';
    final TextEditingController activeTitleCtrl =
        isEn ? _enTitleController : _titleController;
    final TextEditingController activeSummaryCtrl =
        isEn ? _enSummaryController : _summaryController;
    final TextEditingController activeDescCtrl =
        isEn ? _enDescriptionController : _descriptionController;
    final TextEditingController activeCatCtrl =
        isEn ? _enCategoryController : _categoryController;
    final TextEditingController activeTagInputCtrl =
        isEn ? _enTagInputController : _tagInputController;
    final List<String> activeTags = isEn ? _enTags : _tags;

    return AlertDialog(
      key: const Key('catalog_item_editor_dialog'),
      title: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: <Widget>[
          Text(
            widget.existing == null
                ? 'Nueva Ficha de Catálogo'
                : 'Editar Ficha · ${widget.existing!.itemId}',
          ),
          Wrap(
            spacing: 6,
            children: <Widget>[
              ChoiceChip(
                key: const Key('catalog_item_locale_es'),
                label: const Text('ES (Base)'),
                selected: !isEn,
                onSelected: _saving
                    ? null
                    : (_) => setState(() => _editLocale = 'es'),
              ),
              ChoiceChip(
                key: const Key('catalog_item_locale_en'),
                label: const Text('EN (Inglés)'),
                selected: isEn,
                onSelected: _saving
                    ? null
                    : (_) => setState(() => _editLocale = 'en'),
              ),
            ],
          ),
        ],
      ),
      content: SizedBox(
        width: 740,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                isEn
                    ? 'Traducción manual al inglés (0 tokens). Los campos que dejes vacíos mostrarán automáticamente el texto base en español.'
                    : 'Todos los campos son opcionales, con la única regla de tener >= 1 campo relleno.',
                style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              if (_errorMessage != null) ...<Widget>[
                AdminStatusBanner(
                  key: const Key('catalog_item_validation_error'),
                  message: _errorMessage!,
                  color: AdminColors.of(context).danger,
                  icon: Icons.error_outline,
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                key: Key(isEn ? 'catalog_item_title_en_input' : 'catalog_item_title_input'),
                controller: activeTitleCtrl,
                onChanged: (_) => setState(() => _errorMessage = null),
                decoration: InputDecoration(
                  labelText: isEn ? 'Title (EN, optional)' : 'Título (opcional)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: Key(isEn ? 'catalog_item_summary_en_input' : 'catalog_item_summary_input'),
                controller: activeSummaryCtrl,
                maxLines: 2,
                onChanged: (_) => setState(() => _errorMessage = null),
                decoration: InputDecoration(
                  labelText: isEn ? 'Short summary (EN, optional)' : 'Resumen breve (opcional)',
                ),
              ),
              const SizedBox(height: 10),
              AdminExpandableTextField(
                fieldKey: Key(
                  isEn ? 'catalog_item_description_en_input' : 'catalog_item_description_input',
                ),
                controller: activeDescCtrl,
                labelText: isEn
                    ? 'Detailed description (EN, optional)'
                    : 'Descripción detallada (opcional)',
                minLines: 3,
                maxLines: 8,
                onChanged: (_) => setState(() => _errorMessage = null),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('catalog_item_url_input'),
                controller: _urlController,
                onChanged: (_) => setState(() => _errorMessage = null),
                decoration: const InputDecoration(
                  labelText: 'URL externa o demo (opcional)',
                  hintText: 'https://...',
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  if (widget.onUploadMediaFile != null)
                    OutlinedButton.icon(
                      key: const Key('catalog_item_upload_media_button'),
                      onPressed: _uploadingMedia ? null : _uploadDirectMedia,
                      icon: _uploadingMedia
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.add_photo_alternate_outlined, size: 17),
                      label: Text(
                        _uploadingMedia
                            ? 'Subiendo media...'
                            : 'Subir Foto / Vídeo (Signed URL)',
                      ),
                    ),
                  if (widget.availableMedia.isNotEmpty)
                    PopupMenuButton<String>(
                      tooltip: 'Vincular media ya subida al sitio',
                      onSelected: (String assetId) {
                        if (!_mediaAssetIds.contains(assetId)) {
                          setState(() => _mediaAssetIds.add(assetId));
                        }
                      },
                      itemBuilder: (BuildContext _) {
                        return widget.availableMedia
                            .map(
                              (MediaAssetRef asset) => PopupMenuItem<String>(
                                value: asset.assetId,
                                child: Text('${asset.assetId} (${asset.mimeType})'),
                              ),
                            )
                            .toList();
                      },
                      child: const Chip(
                        avatar: Icon(Icons.perm_media_outlined, size: 15),
                        label: Text('Vincular media existente'),
                      ),
                    ),
                ],
              ),
              if (_mediaAssetIds.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _mediaAssetIds
                      .map(
                        (String id) => InputChip(
                          avatar: const Icon(Icons.image_outlined, size: 15),
                          label: Text(id),
                          onDeleted: () =>
                              setState(() => _mediaAssetIds.remove(id)),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      key: Key(isEn ? 'catalog_item_tag_en_input' : 'catalog_item_tag_input'),
                      controller: activeTagInputCtrl,
                      onSubmitted: (_) => _addTag(),
                      decoration: InputDecoration(
                        labelText: isEn
                            ? 'Add tag (EN, optional)'
                            : 'Añadir etiqueta / tag (opcional)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    key: const Key('catalog_item_add_tag_button'),
                    onPressed: _addTag,
                    child: const Text('Añadir Tag'),
                  ),
                ],
              ),
              if (activeTags.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: activeTags
                      .map(
                        (String tag) => InputChip(
                          label: Text(tag),
                          onDeleted: () => setState(() => activeTags.remove(tag)),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: Key(isEn ? 'catalog_item_category_en_input' : 'catalog_item_category_input'),
                controller: activeCatCtrl,
                decoration: InputDecoration(
                  labelText: isEn ? 'Category (EN, optional)' : 'Categoría (opcional)',
                  hintText: isEn
                      ? 'e.g. In progress, Completed, Research'
                      : 'ej. En desarrollo, Completado, Investigación',
                ),
              ),
              if (_attributes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _attributes.entries
                      .map(
                        (MapEntry<String, dynamic> e) => InputChip(
                          label: Text('${e.key}: ${e.value}'),
                          onDeleted: () =>
                              setState(() => _attributes.remove(e.key)),
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          key: const Key('catalog_item_save_button'),
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 17),
          label: const Text('Guardar Ficha'),
        ),
      ],
    );
  }
}

class _CatalogBatchPreviewDialog extends StatefulWidget {
  const _CatalogBatchPreviewDialog({
    required this.response,
    required this.columnLabel,
  });

  final CatalogBatchGenerateResponse response;
  final String Function(CatalogGeneratableField field) columnLabel;

  @override
  State<_CatalogBatchPreviewDialog> createState() =>
      _CatalogBatchPreviewDialogState();
}

class _CatalogBatchPreviewDialogState
    extends State<_CatalogBatchPreviewDialog> {
  late final Set<String> _selectedIds;

  @override
  void initState() {
    super.initState();
    _selectedIds = widget.response.changes
        .map((CatalogBatchFieldDiff d) => d.itemId)
        .toSet();
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, List<CatalogBatchFieldDiff>> grouped =
        <String, List<CatalogBatchFieldDiff>>{};
    for (final CatalogBatchFieldDiff diff in widget.response.changes) {
      grouped.putIfAbsent(diff.itemId, () => <CatalogBatchFieldDiff>[]).add(diff);
    }

    return AlertDialog(
      key: const Key('catalog_batch_preview_dialog'),
      title: Text(
        widget.response.itemsCreated > 0
            ? 'Cambios propuestos por IA (${grouped.length} fichas · ${widget.response.itemsCreated} nuevas · ${widget.response.changes.length} campos)'
            : 'Cambios propuestos por IA (${grouped.length} fichas · ${widget.response.changes.length} campos)',
      ),
      content: SizedBox(
        width: 760,
        height: 460,
        child: ListView(
          children: grouped.entries.map((
            MapEntry<String, List<CatalogBatchFieldDiff>> entry,
          ) {
            final String itemId = entry.key;
            final List<CatalogBatchFieldDiff> diffs = entry.value;
            final String label = diffs.first.itemLabel;
            final bool isNewItem =
                diffs.any((CatalogBatchFieldDiff d) => d.isNewItem);
            final bool checked = _selectedIds.contains(itemId);
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: CheckboxListTile(
                value: checked,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (bool? val) {
                  setState(() {
                    if (val == true) {
                      _selectedIds.add(itemId);
                    } else {
                      _selectedIds.remove(itemId);
                    }
                  });
                },
                title: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (isNewItem)
                      AdminTagChip(
                        label: 'Nueva ficha',
                        color: AdminColors.of(context).accent,
                      ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: diffs.map((CatalogBatchFieldDiff diff) {
                    final String before = diff.beforeValue.trim().isEmpty
                        ? '(vacío)'
                        : diff.beforeValue.trim();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            widget.columnLabel(diff.field),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AdminColors.of(context).primarySoft,
                            ),
                          ),
                          Text(
                            'Antes: $before',
                            style: TextStyle(
                              fontSize: 12,
                              color: AdminColors.of(context).textMuted,
                            ),
                          ),
                          Text(
                            'Después: ${diff.afterValue}',
                            style: TextStyle(
                              fontSize: 12,
                              color: AdminColors.of(context).accent,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            );
          }).toList(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Descartar'),
        ),
        FilledButton.icon(
          key: const Key('catalog_batch_apply_changes_button'),
          onPressed: _selectedIds.isEmpty
              ? null
              : () => Navigator.of(context).pop(_selectedIds),
          icon: const Icon(Icons.check, size: 17),
          label: Text('Aplicar a ${_selectedIds.length} fichas'),
        ),
      ],
    );
  }
}
