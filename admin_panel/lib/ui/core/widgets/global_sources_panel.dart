import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../../../domain/use_cases/plan_and_build_use_case.dart';
import '../theme/admin_theme.dart';
import '../utils/picked_local_file.dart';
import '../utils/web_file_picker.dart';
import 'admin_widgets.dart';

/// Unified Global Context Sources & Multimedia panel shared across
/// `Crear Proyecto`, `Revisar Planes`, and `Mis Sitios Web`.
class GlobalSourcesPanel extends StatefulWidget {
  const GlobalSourcesPanel({
    super.key,
    this.cardKey,
    this.dropZoneKey,
    this.pickButtonKey,
    this.sourceInputKey,
    this.addSourceButtonKey,
    this.keyPrefix = '',
    required this.title,
    required this.subtitle,
    required this.sources,
    required this.isUploading,
    required this.onFilesPicked,
    required this.onAddAutoDetectedSource,
    required this.onRemoveSource,
    this.onToggleSync,
    this.pickFilesOverride,
    this.headerActions = const <Widget>[],
    this.hasGalleryMediaBanner = false,
  });

  final Key? cardKey;
  final Key? dropZoneKey;
  final Key? pickButtonKey;
  final Key? sourceInputKey;
  final Key? addSourceButtonKey;
  final String keyPrefix;
  final String title;
  final String subtitle;
  final List<ContextSource> sources;
  final bool isUploading;
  final Future<void> Function(List<PickedLocalFile> files) onFilesPicked;
  final ValueChanged<String> onAddAutoDetectedSource;
  final ValueChanged<String> onRemoveSource;
  final void Function(String sourceId, bool syncEnabled)? onToggleSync;
  final Future<List<PickedLocalFile>> Function()? pickFilesOverride;
  final List<Widget> headerActions;
  final bool hasGalleryMediaBanner;

  @override
  State<GlobalSourcesPanel> createState() => _GlobalSourcesPanelState();
}

class _GlobalSourcesPanelState extends State<GlobalSourcesPanel> {
  final TextEditingController _sourceUriController = TextEditingController();
  SourceType _detectedPreviewType = SourceType.githubRepo;

  @override
  void initState() {
    super.initState();
    _sourceUriController.addListener(_onSourceInputChanged);
  }

  @override
  void dispose() {
    _sourceUriController.removeListener(_onSourceInputChanged);
    _sourceUriController.dispose();
    super.dispose();
  }

  void _onSourceInputChanged() {
    final String text = _sourceUriController.text.trim();
    final SourceType nextType = text.isEmpty
        ? SourceType.githubRepo
        : PlanAndBuildUseCase.autoDetectContextSourceType(text);
    if (nextType != _detectedPreviewType && mounted) {
      setState(() => _detectedPreviewType = nextType);
    }
  }

  Future<void> _openPicker() async {
    final Future<List<PickedLocalFile>> Function() picker =
        widget.pickFilesOverride ?? pickLocalFiles;
    final List<PickedLocalFile> files = await picker();
    if (files.isNotEmpty) {
      await widget.onFilesPicked(files);
    }
  }

  IconData _sourceIcon(ContextSource src) {
    final String mime = (src.metadata['mime_type'] ?? '').toLowerCase();
    if (src.sourceType == SourceType.pdfDocument || mime == 'application/pdf') {
      return Icons.picture_as_pdf_outlined;
    }
    if (src.sourceType == SourceType.mediaAsset) {
      return mime.startsWith('video/')
          ? Icons.videocam_outlined
          : Icons.image_outlined;
    }
    if (src.sourceType == SourceType.githubRepo) {
      return Icons.code;
    }
    if (src.sourceType == SourceType.markdownUrl) {
      return Icons.link;
    }
    return Icons.description_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return AdminSectionCard(
      key: widget.cardKey,
      title: widget.title,
      subtitle: widget.subtitle,
      icon: Icons.source_outlined,
      iconColor: AdminColors.accent,
      countBadge: '${widget.sources.length}',
      headerTrailing: widget.headerActions.isEmpty
          ? null
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.headerActions,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: widget.dropZoneKey,
              borderRadius: BorderRadius.circular(10),
              onTap: widget.isUploading ? null : _openPicker,
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(
                  color: AdminColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AdminColors.border),
                ),
                child: Column(
                  children: <Widget>[
                    const Icon(
                      Icons.upload_file_outlined,
                      color: AdminColors.accent,
                      size: 28,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Fuentes Globales del Sitio (HTML, RAG, Catálogo y Evaluador)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'PDF · Vídeos (.mp4, .webm) · Imágenes (.webp, .png, .jpg) · Texto/Tablas (.md, .txt, .csv, .json)',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AdminColors.textMuted, fontSize: 11),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      key: widget.pickButtonKey,
                      onPressed: widget.isUploading ? null : _openPicker,
                      icon: widget.isUploading
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.folder_open_outlined, size: 18),
                      label: Text(
                        widget.isUploading
                            ? 'Subiendo a GCS...'
                            : 'Seleccionar Archivo(s)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: widget.sourceInputKey,
                  controller: _sourceUriController,
                  minLines: 2,
                  maxLines: 5,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    labelText:
                        'URL (GitHub / markdown.new / web) o texto/rúbrica global',
                    hintText:
                        'https://github.com/usuario/repo, https://... o texto de contexto/rúbrica...',
                    alignLabelWithHint: true,
                    suffixIcon: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          _detectedPreviewType.value,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: widget.addSourceButtonKey,
                onPressed: () {
                  if (_sourceUriController.text.trim().isNotEmpty) {
                    widget.onAddAutoDetectedSource(_sourceUriController.text);
                    _sourceUriController.clear();
                  }
                },
                icon: const Icon(Icons.add),
                label: const Text('Añadir'),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(),
          ),
          if (widget.hasGalleryMediaBanner) ...<Widget>[
            const AdminTagChip(
              label: 'Se mostrará automáticamente en MediaGalleryIsland de la web',
              color: AdminColors.accent,
              icon: Icons.visibility_outlined,
            ),
            const SizedBox(height: 8),
          ],
          if (widget.sources.isEmpty)
            const Text(
              'No hay fuentes globales añadidas todavía.',
              style: TextStyle(color: AdminColors.textMuted),
            )
          else
            ...widget.sources.map((ContextSource src) {
              final String? mime = src.metadata['mime_type'];
              final String subtitle = mime != null && mime.isNotEmpty
                  ? '$mime · ${src.uriOrRef}'
                  : '${src.sourceType.value} · ${src.uriOrRef}';
              return ListTile(
                key: Key('${widget.keyPrefix}global_source_${src.sourceId}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(_sourceIcon(src), color: AdminColors.accent, size: 20),
                title: Text(
                  src.title ?? src.uriOrRef,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AdminColors.textMuted, fontSize: 12),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (widget.onToggleSync != null)
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('Sync', style: TextStyle(fontSize: 11)),
                        selected: src.syncEnabled,
                        onSelected: (bool val) =>
                            widget.onToggleSync!(src.sourceId, val),
                      ),
                    const SizedBox(width: 6),
                    AdminDangerIconButton(
                      tooltip: 'Eliminar fuente global',
                      onPressed: () => widget.onRemoveSource(src.sourceId),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
