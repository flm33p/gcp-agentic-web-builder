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
  final Set<CatalogGeneratableField> _selectedColumns = <CatalogGeneratableField>{
    CatalogGeneratableField.summary,
    CatalogGeneratableField.tags,
  };
  bool _onlyEmptyFields = true;
  final TextEditingController _allowedTagsController = TextEditingController();
  final TextEditingController _batchInstructionsController =
      TextEditingController();
  CatalogBatchGenerateResponse? _lastBatchResult;
  String? _localError;

  @override
  void dispose() {
    _allowedTagsController.dispose();
    _batchInstructionsController.dispose();
    super.dispose();
  }

  String _columnLabel(CatalogGeneratableField field) {
    return switch (field) {
      CatalogGeneratableField.title => 'Título',
      CatalogGeneratableField.summary => 'Resumen',
      CatalogGeneratableField.description => 'Descripción',
      CatalogGeneratableField.tags => 'Etiquetas (Tags)',
      CatalogGeneratableField.url => 'URL',
      CatalogGeneratableField.attributes => 'Atributos',
    };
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
      });
      return;
    }
    if (widget.items.isEmpty) {
      setState(() {
        _localError = 'Añade al menos una ficha antes de ejecutar el lote IA.';
      });
      return;
    }
    setState(() => _localError = null);

    final List<String> allowedTags = _allowedTagsController.text
        .split(',')
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    final CatalogBatchGenerateResponse? resp = await widget.onBatchGenerate(
      CatalogBatchGenerateRequest(
        collectionName: widget.collectionName,
        targetColumns: _selectedColumns.toList(),
        onlyEmptyFields: _onlyEmptyFields,
        allowedTags: allowedTags,
        instructions: _batchInstructionsController.text.trim(),
      ),
    );
    if (resp != null && mounted) {
      setState(() => _lastBatchResult = resp);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdminSectionCard(
      key: widget.panelKey,
      title: widget.title,
      subtitle: widget.subtitle,
      countBadge: '${widget.items.length}',
      icon: Icons.view_list_outlined,
      iconColor: AdminColors.accent,
      headerTrailing: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          FilledButton.icon(
            key: Key('${widget.keyPrefix}catalog_add_item_button'),
            onPressed: widget.isLoading ? null : () => _openItemDialog(),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('+ Nueva Ficha'),
          ),
          if (widget.headerTrailing != null) widget.headerTrailing!,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AdminColors.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Icon(Icons.auto_awesome, size: 17, color: AdminColors.primarySoft),
                    Text(
                      'Generación IA en Lote por Columna',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    AdminTagChip(
                      label: 'Multimodal + System 1 Tags',
                      color: AdminColors.accent,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Activa los toggles de las columnas que quieres rellenar con IA (analizando fotos/vídeos adjuntos y metadatos). Si defines etiquetas cerradas, se clasifican con el Decision Model.',
                  style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CatalogGeneratableField.values
                      .map((CatalogGeneratableField field) {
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
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile(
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
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: Key('${widget.keyPrefix}catalog_batch_allowed_tags'),
                        controller: _allowedTagsController,
                        decoration: const InputDecoration(
                          labelText: 'Etiquetas cerradas opcionales (coma)',
                          hintText: 'Cloud, IA, Open Source',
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
                  minLines: 3,
                  maxLines: 6,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    FilledButton.tonalIcon(
                      key: Key('${widget.keyPrefix}catalog_batch_generate_button'),
                      onPressed: widget.isBatchGenerating ? null : _runBatchAi,
                      icon: widget.isBatchGenerating
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high_outlined, size: 17),
                      label: Text(
                        widget.isBatchGenerating
                            ? 'Generando columnas...'
                            : 'Generar columnas con IA',
                      ),
                    ),
                    if (_lastBatchResult != null)
                      AdminTagChip(
                        label:
                            '${_lastBatchResult!.itemsProcessed} fichas · ${_lastBatchResult!.fieldsFilled} campos rellenos${_lastBatchResult!.usedDecisionModelForTags ? " · Tags System 1" : ""}',
                        color: AdminColors.accent,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_localError != null) ...<Widget>[
            const SizedBox(height: 10),
            AdminStatusBanner(
              message: _localError!,
              color: AdminColors.danger,
              icon: Icons.error_outline,
            ),
          ],
          const SizedBox(height: 14),
          if (widget.isLoading && widget.items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (widget.items.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AdminColors.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AdminColors.borderSubtle),
              ),
              child: const Text(
                'Aún no hay fichas en este catálogo. Pulsa "+ Nueva Ficha" y rellena al menos 1 campo (p. ej. solo una foto/vídeo o solo un título) para que la IA complete el resto.',
                style: TextStyle(color: AdminColors.textMuted, fontSize: 12.5),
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
                  color: AdminColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AdminColors.border),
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
                              if (item.manuallyEdited)
                                const AdminTagChip(
                                  label: 'Editado manual',
                                  color: AdminColors.primarySoft,
                                ),
                              if (item.mediaAssetIds.isNotEmpty)
                                AdminTagChip(
                                  label: '${item.mediaAssetIds.length} media',
                                  color: AdminColors.accent,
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
                        style: const TextStyle(
                          color: AdminColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    if (item.url != null && item.url!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        item.url!,
                        style: const TextStyle(
                          color: AdminColors.accent,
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
                                color: AdminColors.textSecondary,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              );
            }),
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
  late final TextEditingController _titleController;
  late final TextEditingController _summaryController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _urlController;
  final TextEditingController _tagInputController = TextEditingController();
  final TextEditingController _attrKeyController = TextEditingController();
  final TextEditingController _attrValueController = TextEditingController();

  late final List<String> _tags;
  late final List<String> _mediaAssetIds;
  late final Map<String, dynamic> _attributes;

  bool _uploadingMedia = false;
  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final CatalogItem? ex = widget.existing;
    _titleController = TextEditingController(text: ex?.title ?? '');
    _summaryController = TextEditingController(text: ex?.summary ?? '');
    _descriptionController = TextEditingController(text: ex?.description ?? '');
    _urlController = TextEditingController(text: ex?.url ?? '');
    _tags = List<String>.from(ex?.tags ?? const <String>[]);
    _mediaAssetIds = List<String>.from(ex?.mediaAssetIds ?? const <String>[]);
    _attributes = Map<String, dynamic>.from(
      ex?.attributes ?? const <String, dynamic>{},
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    _descriptionController.dispose();
    _urlController.dispose();
    _tagInputController.dispose();
    _attrKeyController.dispose();
    _attrValueController.dispose();
    super.dispose();
  }

  bool get _hasAtLeastOneField => AdminRepository.hasCatalogItemContent(
        title: _titleController.text,
        summary: _summaryController.text,
        description: _descriptionController.text,
        url: _urlController.text,
        tags: _tags,
        mediaAssetIds: _mediaAssetIds,
        attributes: _attributes,
      );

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
    final String clean = _tagInputController.text.trim();
    if (clean.isNotEmpty && !_tags.contains(clean)) {
      setState(() {
        _tags.add(clean);
        _tagInputController.clear();
        _errorMessage = null;
      });
    }
  }

  void _addAttribute() {
    final String k = _attrKeyController.text.trim();
    final String v = _attrValueController.text.trim();
    if (k.isNotEmpty && v.isNotEmpty) {
      setState(() {
        _attributes[k] = v;
        _attrKeyController.clear();
        _attrValueController.clear();
        _errorMessage = null;
      });
    }
  }

  Future<void> _submit() async {
    if (!_hasAtLeastOneField) {
      setState(() {
        _errorMessage =
            'Todos los campos son opcionales, pero debes rellenar al menos 1 campo (foto/vídeo, título, resumen, descripción, tag, URL o atributo).';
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
      final String? cleanSummary = _summaryController.text.trim().isEmpty
          ? null
          : _summaryController.text.trim();
      final String? cleanDesc = _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim();
      final String? cleanUrl = _urlController.text.trim().isEmpty
          ? null
          : _urlController.text.trim();

      final bool ok = await widget.onSave(
        UpsertCatalogItemRequest(
          collectionName: widget.collectionName,
          title: cleanTitle,
          summary: cleanSummary,
          description: cleanDesc,
          url: cleanUrl,
          tags: List<String>.from(_tags),
          mediaAssetIds: List<String>.from(_mediaAssetIds),
          attributes: Map<String, dynamic>.from(_attributes),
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
    return AlertDialog(
      key: const Key('catalog_item_editor_dialog'),
      title: Text(
        widget.existing == null
            ? 'Nueva Ficha de Catálogo'
            : 'Editar Ficha · ${widget.existing!.itemId}',
      ),
      content: SizedBox(
        width: 740,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text(
                'Todos los campos son opcionales, con la única regla de tener >= 1 campo relleno.',
                style: TextStyle(color: AdminColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              if (_errorMessage != null) ...<Widget>[
                AdminStatusBanner(
                  key: const Key('catalog_item_validation_error'),
                  message: _errorMessage!,
                  color: AdminColors.danger,
                  icon: Icons.error_outline,
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                key: const Key('catalog_item_title_input'),
                controller: _titleController,
                onChanged: (_) => setState(() => _errorMessage = null),
                decoration: const InputDecoration(
                  labelText: 'Título (opcional)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('catalog_item_summary_input'),
                controller: _summaryController,
                maxLines: 2,
                onChanged: (_) => setState(() => _errorMessage = null),
                decoration: const InputDecoration(
                  labelText: 'Resumen breve (opcional)',
                ),
              ),
              const SizedBox(height: 10),
              AdminExpandableTextField(
                fieldKey: const Key('catalog_item_description_input'),
                controller: _descriptionController,
                labelText: 'Descripción detallada (opcional)',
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
                      key: const Key('catalog_item_tag_input'),
                      controller: _tagInputController,
                      onSubmitted: (_) => _addTag(),
                      decoration: const InputDecoration(
                        labelText: 'Añadir etiqueta / tag (opcional)',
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
              if (_tags.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _tags
                      .map(
                        (String tag) => InputChip(
                          label: Text(tag),
                          onDeleted: () => setState(() => _tags.remove(tag)),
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
                      key: const Key('catalog_item_attr_key_input'),
                      controller: _attrKeyController,
                      decoration: const InputDecoration(
                        labelText: 'Atributo clave (opcional)',
                        hintText: 'ej. gpu',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('catalog_item_attr_value_input'),
                      controller: _attrValueController,
                      decoration: const InputDecoration(
                        labelText: 'Valor',
                        hintText: 'ej. RTX 4070',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: _addAttribute,
                    child: const Text('Añadir'),
                  ),
                ],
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
