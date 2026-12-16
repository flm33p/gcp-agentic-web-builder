import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../utils/html_text_editor.dart';

/// Opens the 0-token dual Text/Code editor modal for a published [SiteSpec].
Future<UpdateSiteContentResponse?> showSiteContentEditorDialog(
  BuildContext context, {
  required SiteSpec spec,
  required Future<UpdateSiteContentResponse> Function(
    UpdateSiteContentRequest request,
  ) onSave,
}) {
  return showDialog<UpdateSiteContentResponse>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) {
      return SiteContentEditorDialog(spec: spec, onSave: onSave);
    },
  );
}

/// Standalone modal wrapper around [SiteContentEditorPane].
class SiteContentEditorDialog extends StatelessWidget {
  const SiteContentEditorDialog({
    super.key,
    required this.spec,
    required this.onSave,
  });

  final SiteSpec spec;
  final Future<UpdateSiteContentResponse> Function(
    UpdateSiteContentRequest request,
  ) onSave;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1020, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.edit_note),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Editar Contenido / Código · ${spec.subdomain} (v${spec.version})',
                      style: Theme.of(context).textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SiteContentEditorPane(
                  spec: spec,
                  onSave: onSave,
                  onSaved: (UpdateSiteContentResponse resp) {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop(resp);
                    }
                  },
                  onCancel: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reusable 0-token dual Text/Code editor pane embedded in both the standalone
/// modal and the unified 5-tab SiteEditorDialog.
class SiteContentEditorPane extends StatefulWidget {
  const SiteContentEditorPane({
    super.key,
    required this.spec,
    required this.onSave,
    this.onSaved,
    this.onCancel,
  });

  final SiteSpec spec;
  final Future<UpdateSiteContentResponse> Function(
    UpdateSiteContentRequest request,
  ) onSave;
  final ValueChanged<UpdateSiteContentResponse>? onSaved;
  final VoidCallback? onCancel;

  @override
  State<SiteContentEditorPane> createState() => _SiteContentEditorPaneState();
}

class _SiteContentEditorPaneState extends State<SiteContentEditorPane>
    with SingleTickerProviderStateMixin {
  late final TabController _modeTabController;
  late List<PageBlockSpec> _blocks;
  late Map<String, String> _titleI18n;
  late Map<String, String> _metaDescI18n;
  late Map<String, String> _footerBrandI18n;
  late Map<String, String> _footerTaglineI18n;
  late Map<String, String> _footerCopyrightI18n;
  late bool _footerShowPoweredBy;
  late bool _footerShowSections;
  late List<FooterLinkSpec> _footerCustomLinks;
  bool _editingFooter = false;
  late List<String> _locales;
  late String _activeLocale;
  int _selectedBlockIndex = 0;

  final TextEditingController _pageTitleCtrl = TextEditingController();
  final TextEditingController _pageDescCtrl = TextEditingController();
  final TextEditingController _footerBrandCtrl = TextEditingController();
  final TextEditingController _footerTaglineCtrl = TextEditingController();
  final TextEditingController _footerCopyrightCtrl = TextEditingController();
  final TextEditingController _footerLinkLabelEsCtrl = TextEditingController();
  final TextEditingController _footerLinkLabelEnCtrl = TextEditingController();
  final TextEditingController _footerLinkUrlCtrl = TextEditingController();
  final TextEditingController _slotTitleCtrl = TextEditingController();
  final TextEditingController _htmlCodeCtrl = TextEditingController();
  final TextEditingController _cssCodeCtrl = TextEditingController();
  final TextEditingController _changeSummaryCtrl = TextEditingController(
    text: 'Edición manual de contenido y código',
  );

  List<EditableHtmlTextSegment> _textSegments =
      <EditableHtmlTextSegment>[];
  final Map<int, TextEditingController> _segmentCtrls =
      <int, TextEditingController>{};
  String _textModeBaseHtml = '';
  int _lastModeTabIndex = 0;

  bool _saving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _modeTabController = TabController(length: 2, vsync: this);
    _modeTabController.addListener(() {
      if (_modeTabController.indexIsChanging) {
        return;
      }
      if (_modeTabController.index == _lastModeTabIndex) {
        return;
      }
      _lastModeTabIndex = _modeTabController.index;
      if (_modeTabController.index == 0 && mounted) {
        setState(_refreshSegmentsFromActiveBlock);
      }
    });

    _hydrateFromSpec(widget.spec);
  }

  void _hydrateFromSpec(SiteSpec spec) {
    _locales = spec.supportedLocales
        .map((LocaleCode l) => l.value)
        .toList();
    if (_locales.isEmpty) {
      _locales = <String>['es'];
    }
    _activeLocale = spec.defaultLocale.value;
    if (!_locales.contains(_activeLocale)) {
      _activeLocale = _locales.first;
    }

    final PageSpec? page =
        spec.pages.isNotEmpty ? spec.pages.first : null;
    _titleI18n = Map<String, String>.from(
      page?.titleI18n ?? <String, String>{_activeLocale: spec.subdomain},
    );
    _metaDescI18n = Map<String, String>.from(
      page?.metaDescriptionI18n ?? <String, String>{_activeLocale: ''},
    );
    final FooterConfig? existingFooter = spec.footerConfig;
    _footerBrandI18n = Map<String, String>.from(
      existingFooter?.brandI18n ?? const <String, String>{},
    );
    _footerTaglineI18n = Map<String, String>.from(
      existingFooter?.taglineI18n ?? const <String, String>{},
    );
    _footerCopyrightI18n = Map<String, String>.from(
      existingFooter?.copyrightI18n ?? const <String, String>{},
    );
    _footerShowPoweredBy = existingFooter?.showPoweredBy ?? true;
    _footerShowSections = existingFooter?.showSections ?? true;
    _footerCustomLinks = List<FooterLinkSpec>.from(
      existingFooter?.customLinks ?? const <FooterLinkSpec>[],
    );
    _editingFooter = false;
    final List<PageBlockSpec> sortedBlocks =
        List<PageBlockSpec>.from(page?.blocks ?? const <PageBlockSpec>[])
          ..sort((PageBlockSpec a, PageBlockSpec b) => a.order.compareTo(b.order));
    _blocks = sortedBlocks;
    _selectedBlockIndex = 0;

    _syncLocaleHeaderControllers();
    _loadSelectedBlockControllers();
  }

  @override
  void didUpdateWidget(covariant SiteContentEditorPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec.specId != widget.spec.specId ||
        oldWidget.spec.version != widget.spec.version) {
      _hydrateFromSpec(widget.spec);
    }
  }

  @override
  void dispose() {
    _modeTabController.dispose();
    _pageTitleCtrl.dispose();
    _pageDescCtrl.dispose();
    _footerBrandCtrl.dispose();
    _footerTaglineCtrl.dispose();
    _footerCopyrightCtrl.dispose();
    _footerLinkLabelEsCtrl.dispose();
    _footerLinkLabelEnCtrl.dispose();
    _footerLinkUrlCtrl.dispose();
    _slotTitleCtrl.dispose();
    _htmlCodeCtrl.dispose();
    _cssCodeCtrl.dispose();
    _changeSummaryCtrl.dispose();
    _disposeSegmentControllers();
    super.dispose();
  }

  void _disposeSegmentControllers() {
    for (final TextEditingController c in _segmentCtrls.values) {
      c.dispose();
    }
    _segmentCtrls.clear();
  }

  void _syncLocaleHeaderControllers() {
    _pageTitleCtrl.text = _titleI18n[_activeLocale] ?? '';
    _pageDescCtrl.text = _metaDescI18n[_activeLocale] ?? '';
    _footerBrandCtrl.text = _footerBrandI18n[_activeLocale] ?? '';
    _footerTaglineCtrl.text = _footerTaglineI18n[_activeLocale] ?? '';
    _footerCopyrightCtrl.text = _footerCopyrightI18n[_activeLocale] ?? '';
  }

  void _commitHeaderControllers() {
    _titleI18n[_activeLocale] = _pageTitleCtrl.text;
    _metaDescI18n[_activeLocale] = _pageDescCtrl.text;
    _footerBrandI18n[_activeLocale] = _footerBrandCtrl.text;
    _footerTaglineI18n[_activeLocale] = _footerTaglineCtrl.text;
    _footerCopyrightI18n[_activeLocale] = _footerCopyrightCtrl.text;
  }

  void _addFooterCustomLink() {
    final String url = _footerLinkUrlCtrl.text.trim();
    final String labelEs = _footerLinkLabelEsCtrl.text.trim();
    final String labelEn = _footerLinkLabelEnCtrl.text.trim();
    if (url.isEmpty || (labelEs.isEmpty && labelEn.isEmpty)) {
      return;
    }
    setState(() {
      _footerCustomLinks.add(
        FooterLinkSpec(
          labelEs: labelEs.isNotEmpty ? labelEs : labelEn,
          labelEn: labelEn.isNotEmpty ? labelEn : labelEs,
          url: url,
        ),
      );
      _footerLinkLabelEsCtrl.clear();
      _footerLinkLabelEnCtrl.clear();
      _footerLinkUrlCtrl.clear();
    });
  }

  String _slotTitleForLocale(PageBlockSpec blk, String loc) {
    final Map<String, dynamic> props =
        blk.component?.props ?? const <String, dynamic>{};
    final Object? byLoc = props['title_$loc'];
    if (byLoc is String && byLoc.trim().isNotEmpty) {
      return byLoc;
    }
    if (loc == widget.spec.defaultLocale.value) {
      final Object? defTitle = props['title'];
      if (defTitle is String && defTitle.trim().isNotEmpty) {
        return defTitle;
      }
    }
    for (final String fbKey in <String>['title', 'title_es', 'title_en']) {
      final Object? val = props[fbKey];
      if (val is String && val.trim().isNotEmpty) {
        return val;
      }
    }
    return '';
  }

  void _loadSelectedBlockControllers() {
    if (_blocks.isEmpty) {
      _selectedBlockIndex = 0;
      _slotTitleCtrl.text = '';
      _htmlCodeCtrl.text = '';
      _cssCodeCtrl.text = '';
      _disposeSegmentControllers();
      _textSegments = <EditableHtmlTextSegment>[];
      return;
    }
    _selectedBlockIndex = _selectedBlockIndex.clamp(0, _blocks.length - 1);
    final PageBlockSpec blk = _blocks[_selectedBlockIndex];
    if (blk.kind == PageBlockKind.specialSlot) {
      _slotTitleCtrl.text = _slotTitleForLocale(blk, _activeLocale);
      _htmlCodeCtrl.text = '';
      _cssCodeCtrl.text = '';
      _disposeSegmentControllers();
      _textSegments = <EditableHtmlTextSegment>[];
      return;
    }
    _slotTitleCtrl.text = '';
    if (blk.kind == PageBlockKind.sandboxIframe) {
      _htmlCodeCtrl.text = blk.sandboxIframe?.htmlContent ?? '';
      _cssCodeCtrl.text = '';
    } else {
      _htmlCodeCtrl.text = blk.htmlI18n[_activeLocale] ??
          blk.htmlI18n[widget.spec.defaultLocale.value] ??
          '';
      _cssCodeCtrl.text = blk.scopedCss;
    }
    _refreshSegmentsFromActiveBlock();
  }

  void _refreshSegmentsFromActiveBlock() {
    _disposeSegmentControllers();
    if (_blocks.isEmpty) {
      _textSegments = <EditableHtmlTextSegment>[];
      _textModeBaseHtml = '';
      return;
    }
    final PageBlockSpec blk = _blocks[_selectedBlockIndex];
    if (blk.kind != PageBlockKind.freeHtml) {
      _textSegments = <EditableHtmlTextSegment>[];
      _textModeBaseHtml = '';
      return;
    }
    _textModeBaseHtml = _htmlCodeCtrl.text;
    final List<EditableHtmlTextSegment> parsed =
        extractEditableHtmlTextSegments(_textModeBaseHtml);
    _textSegments = parsed;
    for (final EditableHtmlTextSegment seg in parsed) {
      _segmentCtrls[seg.index] = TextEditingController(text: seg.text);
    }
  }

  void _commitCurrentBlockToState() {
    _commitHeaderControllers();
    if (_blocks.isEmpty || _selectedBlockIndex >= _blocks.length) {
      return;
    }
    final PageBlockSpec blk = _blocks[_selectedBlockIndex];
    if (blk.kind == PageBlockKind.specialSlot) {
      final ComponentSpec? comp = blk.component;
      if (comp != null) {
        final Map<String, dynamic> nextProps =
            Map<String, dynamic>.from(comp.props);
        final String trimmed = _slotTitleCtrl.text.trim();
        nextProps['title_$_activeLocale'] = trimmed;
        if (_activeLocale == widget.spec.defaultLocale.value) {
          nextProps['title'] = trimmed;
        }
        _blocks[_selectedBlockIndex] = blk.copyWith(
          component: comp.copyWith(props: nextProps),
        );
      }
      return;
    }
    if (blk.kind == PageBlockKind.sandboxIframe) {
      final SandboxIframeConfig baseSb = blk.sandboxIframe ??
          const SandboxIframeConfig(enabled: true, htmlContent: '');
      _blocks[_selectedBlockIndex] = blk.copyWith(
        sandboxIframe: baseSb.copyWith(htmlContent: _htmlCodeCtrl.text),
      );
      return;
    }
    final Map<String, String> nextHtmlI18n = Map<String, String>.from(blk.htmlI18n);
    nextHtmlI18n[_activeLocale] = _htmlCodeCtrl.text;
    _blocks[_selectedBlockIndex] = blk.copyWith(
      htmlI18n: nextHtmlI18n,
      scopedCss: _cssCodeCtrl.text,
    );
  }

  void _applySegmentEdit(int index, String value) {
    final Map<int, String> updates = <int, String>{
      for (final MapEntry<int, TextEditingController> entry
          in _segmentCtrls.entries)
        entry.key: entry.key == index ? value : entry.value.text,
    };
    final String baseHtml =
        _textModeBaseHtml.isNotEmpty ? _textModeBaseHtml : _htmlCodeCtrl.text;
    final String rewritten = applyEditableHtmlTextSegments(
      baseHtml,
      updates,
    );
    _htmlCodeCtrl.text = rewritten;
    final PageBlockSpec blk = _blocks[_selectedBlockIndex];
    final Map<String, String> nextHtml = Map<String, String>.from(blk.htmlI18n);
    nextHtml[_activeLocale] = rewritten;
    _blocks[_selectedBlockIndex] = blk.copyWith(htmlI18n: nextHtml);
  }

  void _switchLocale(String nextLoc) {
    if (nextLoc == _activeLocale) {
      return;
    }
    _commitCurrentBlockToState();
    setState(() {
      _activeLocale = nextLoc;
      _syncLocaleHeaderControllers();
      _loadSelectedBlockControllers();
    });
  }

  void _selectBlock(int idx) {
    if (!_editingFooter && idx == _selectedBlockIndex) {
      return;
    }
    _commitCurrentBlockToState();
    setState(() {
      _editingFooter = false;
      _selectedBlockIndex = idx;
      _loadSelectedBlockControllers();
    });
  }

  void _selectFooter() {
    if (_editingFooter) {
      return;
    }
    _commitCurrentBlockToState();
    setState(() {
      _editingFooter = true;
      _syncLocaleHeaderControllers();
    });
  }

  void _moveBlock(int delta) {
    final int target = _selectedBlockIndex + delta;
    if (target < 0 || target >= _blocks.length) {
      return;
    }
    _commitCurrentBlockToState();
    setState(() {
      final PageBlockSpec item = _blocks.removeAt(_selectedBlockIndex);
      _blocks.insert(target, item);
      _selectedBlockIndex = target;
      for (int i = 0; i < _blocks.length; i++) {
        _blocks[i] = _blocks[i].copyWith(order: i);
      }
      _loadSelectedBlockControllers();
    });
  }

  void _addNewFreeHtmlBlock() {
    _commitCurrentBlockToState();
    final int suffix = _blocks.length + 1;
    final String newId = 'custom-block-$suffix';
    final Map<String, String> htmlMap = <String, String>{
      for (final String loc in _locales)
        loc: loc == 'en'
            ? '<section class="awb-section"><h2>New Section</h2><p>Edit this content from Text Mode or Code Mode.</p></section>'
            : '<section class="awb-section"><h2>Nueva sección</h2><p>Edita este contenido desde el modo texto o código.</p></section>',
    };
    final PageBlockSpec created = PageBlockSpec(
      blockId: newId,
      kind: PageBlockKind.freeHtml,
      order: _blocks.length,
      htmlI18n: htmlMap,
    );
    setState(() {
      _blocks.add(created);
      _selectedBlockIndex = _blocks.length - 1;
      _loadSelectedBlockControllers();
    });
  }

  void _deleteSelectedBlock() {
    if (_blocks.isEmpty) {
      return;
    }
    final PageBlockSpec blk = _blocks[_selectedBlockIndex];
    if (blk.kind == PageBlockKind.specialSlot) {
      final ComponentSpec? comp = blk.component;
      if (comp != null) {
        final Map<String, dynamic> nextProps =
            Map<String, dynamic>.from(comp.props);
        final String trimmed = _slotTitleCtrl.text.trim();
        nextProps['title_$_activeLocale'] = trimmed;
        if (_activeLocale == widget.spec.defaultLocale.value) {
          nextProps['title'] = trimmed;
        }
        _blocks[_selectedBlockIndex] = blk.copyWith(
          component: comp.copyWith(props: nextProps),
        );
      }
      return;
    }
    setState(() {
      _blocks.removeAt(_selectedBlockIndex);
      if (_selectedBlockIndex >= _blocks.length && _blocks.isNotEmpty) {
        _selectedBlockIndex = _blocks.length - 1;
      }
      for (int i = 0; i < _blocks.length; i++) {
        _blocks[i] = _blocks[i].copyWith(order: i);
      }
      _loadSelectedBlockControllers();
    });
  }

  Future<void> _save() async {
    _commitCurrentBlockToState();
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final List<PageBlockSpec> normalized = <PageBlockSpec>[
        for (int i = 0; i < _blocks.length; i++)
          _blocks[i].copyWith(order: i),
      ];
      final String summary = _changeSummaryCtrl.text.trim().isEmpty
          ? 'Edición manual de contenido y código'
          : _changeSummaryCtrl.text.trim();
      final FooterConfig footerCfg = FooterConfig(
        brandI18n: Map<String, String>.from(_footerBrandI18n),
        taglineI18n: Map<String, String>.from(_footerTaglineI18n),
        copyrightI18n: Map<String, String>.from(_footerCopyrightI18n),
        showPoweredBy: _footerShowPoweredBy,
        showSections: _footerShowSections,
        customLinks: List<FooterLinkSpec>.from(_footerCustomLinks),
      );
      final UpdateSiteContentResponse resp = await widget.onSave(
        UpdateSiteContentRequest(
          titleI18n: _titleI18n,
          metaDescriptionI18n: _metaDescI18n,
          footerConfig: footerCfg,
          blocks: normalized,
          changeSummary: summary,
        ),
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = null;
      });
      widget.onSaved?.call(resp);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final PageBlockSpec? activeBlock =
        _blocks.isNotEmpty && _selectedBlockIndex < _blocks.length
            ? _blocks[_selectedBlockIndex]
            : null;
    final bool isSpecialSlot = activeBlock?.kind == PageBlockKind.specialSlot;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _pageTitleCtrl,
                decoration: InputDecoration(
                  labelText: 'Título de página (${_activeLocale.toUpperCase()})',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => _commitHeaderControllers(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _pageDescCtrl,
                decoration: InputDecoration(
                  labelText: 'Meta descripción (${_activeLocale.toUpperCase()})',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => _commitHeaderControllers(),
              ),
            ),
            const SizedBox(width: 8),
            ..._locales.map(
              (String loc) => Padding(
                padding: const EdgeInsets.only(left: 4),
                child: ChoiceChip(
                  label: Text(loc.toUpperCase()),
                  selected: _activeLocale == loc,
                  onSelected: _saving ? null : (_) => _switchLocale(loc),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: 240,
                child: Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 6, 4),
                        child: Row(
                          children: <Widget>[
                            const Expanded(
                              child: Text(
                                'Bloques',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Añadir bloque HTML',
                              icon: const Icon(Icons.add_box_outlined, size: 20),
                              onPressed: _saving ? null : _addNewFreeHtmlBlock,
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: _blocks.isEmpty
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text('Sin bloques aún.'),
                                ),
                              )
                            : ListView.builder(
                                itemCount: _blocks.length,
                                itemBuilder: (BuildContext ctx, int idx) {
                                  final PageBlockSpec b = _blocks[idx];
                                  final bool selected =
                                      !_editingFooter &&
                                      idx == _selectedBlockIndex;
                                  return ListTile(
                                    dense: true,
                                    selected: selected,
                                    leading: Icon(
                                      b.kind == PageBlockKind.specialSlot
                                          ? Icons.widgets_outlined
                                          : b.kind ==
                                                  PageBlockKind.sandboxIframe
                                              ? Icons.web_asset_outlined
                                              : Icons.code,
                                      size: 18,
                                    ),
                                    title: Text(
                                      b.blockId,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      b.kind == PageBlockKind.specialSlot
                                          ? () {
                                              final String slotTitle =
                                                  _slotTitleForLocale(
                                                          b, _activeLocale)
                                                      .trim();
                                              final String slotRef =
                                                  b.slotSectionId ??
                                                      b.component
                                                          ?.componentKind ??
                                                      '';
                                              return slotTitle.isNotEmpty
                                                  ? '$slotTitle ($slotRef)'
                                                  : 'Slot: $slotRef';
                                            }()
                                          : b.kind.value,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    onTap: () => _selectBlock(idx),
                                  );
                                },
                              ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        key: const Key('content_editor_footer_tile'),
                        dense: true,
                        selected: _editingFooter,
                        leading: const Icon(Icons.view_agenda_outlined, size: 18),
                        title: const Text(
                          'Pie de página',
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          _footerCustomLinks.isNotEmpty
                              ? '${_footerCustomLinks.length} enlaces'
                              : 'Marca, copyright y enlaces',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: _selectFooter,
                      ),
                      if (activeBlock != null && !_editingFooter)
                        Padding(
                          padding: const EdgeInsets.all(6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              IconButton(
                                tooltip: 'Subir',
                                icon: const Icon(Icons.arrow_upward, size: 18),
                                onPressed: _selectedBlockIndex > 0 && !_saving
                                    ? () => _moveBlock(-1)
                                    : null,
                              ),
                              IconButton(
                                tooltip: 'Bajar',
                                icon: const Icon(Icons.arrow_downward, size: 18),
                                onPressed: _selectedBlockIndex <
                                            _blocks.length - 1 &&
                                        !_saving
                                    ? () => _moveBlock(1)
                                    : null,
                              ),
                              IconButton(
                                tooltip: isSpecialSlot
                                    ? 'Los slots especiales se gestionan en el Estudio'
                                    : 'Eliminar bloque',
                                icon: Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: isSpecialSlot
                                      ? Colors.grey
                                      : Colors.redAccent,
                                ),
                                onPressed: !isSpecialSlot && !_saving
                                    ? _deleteSelectedBlock
                                    : null,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Card(
                  child: _editingFooter
                      ? _buildFooterEditorPane(context)
                      : activeBlock == null
                          ? const Center(
                              child: Text('Añade o selecciona un bloque para editar.'),
                            )
                          : isSpecialSlot
                          ? Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Slot especial protegido: ${activeBlock.blockId}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Componente: ${activeBlock.component?.componentKind ?? '-'} · '
                                    'Sección: ${activeBlock.slotSectionId ?? '-'}',
                                  ),
                                  const SizedBox(height: 16),
                                  if (activeBlock.component != null) ...<Widget>[
                                    TextField(
                                      key: Key(
                                        'slot_title_field_${activeBlock.blockId}',
                                      ),
                                      controller: _slotTitleCtrl,
                                      enabled: !_saving,
                                      decoration: InputDecoration(
                                        labelText:
                                            'Título de sección (${_activeLocale.toUpperCase()})',
                                        hintText:
                                            'Ej. Proyectos, Evaluador, Asistente...',
                                        border: const OutlineInputBorder(),
                                      ),
                                      onChanged: (_) =>
                                          setState(_commitCurrentBlockToState),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Puedes editar este título por idioma usando los chips ES / EN arriba y guardarlo con 0 tokens. '
                                      'Para editar sus fichas, criterios o RAG usa la pestaña Catálogo o Editar Plan.',
                                      style: TextStyle(fontSize: 12.5),
                                    ),
                                  ] else
                                    const Text(
                                      'Puedes reordenarlo en la lista izquierda. Para editar sus fichas, criterios o RAG usa la pestaña Catálogo o Editar Plan.',
                                    ),
                                ],
                              ),
                            )
                          : Column(
                              children: <Widget>[
                                TabBar(
                                  controller: _modeTabController,
                                  tabs: const <Widget>[
                                    Tab(
                                      icon: Icon(Icons.text_fields),
                                      text: 'Modo Texto',
                                    ),
                                    Tab(
                                      icon: Icon(Icons.code),
                                      text: 'Modo Código',
                                    ),
                                  ],
                                ),
                                Expanded(
                                  child: TabBarView(
                                    controller: _modeTabController,
                                    children: <Widget>[
                                      _buildTextModeTab(activeBlock),
                                      _buildCodeModeTab(activeBlock),
                                    ],
                                  ),
                                ),
                              ],
                            ),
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
                controller: _changeSummaryCtrl,
                decoration: const InputDecoration(
                  labelText: 'Resumen de la versión (para historial y rollback)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            if (widget.onCancel != null) ...<Widget>[
              const SizedBox(width: 10),
              TextButton(
                onPressed: _saving ? null : widget.onCancel,
                child: const Text('Cancelar'),
              ),
            ],
            const SizedBox(width: 10),
            FilledButton.icon(
              key: const Key('content_editor_save_button'),
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Guardar versión (0 tokens)'),
            ),
          ],
        ),
        if (_errorMessage != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            _errorMessage!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }

  Widget _buildFooterEditorPane(BuildContext context) {
    final String loc = _activeLocale.toUpperCase();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Text(
          'Pie de página manual ($loc · 0 tokens)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        const Text(
          'Personaliza la marca, descripción, copyright y enlaces del pie de página por idioma usando los chips ES / EN arriba. Los campos vacíos usan el valor por defecto del sitio.',
          style: TextStyle(fontSize: 12.5),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const Key('footer_brand_input'),
          controller: _footerBrandCtrl,
          enabled: !_saving,
          decoration: InputDecoration(
            labelText: 'Marca / Título en el pie ($loc)',
            hintText: 'Ej. Francisco Latorre Mena',
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => _commitHeaderControllers(),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('footer_tagline_input'),
          controller: _footerTaglineCtrl,
          enabled: !_saving,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: 'Descripción / Subtítulo ($loc)',
            hintText: 'Breve texto bajo la marca en el pie de página',
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => _commitHeaderControllers(),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('footer_copyright_input'),
          controller: _footerCopyrightCtrl,
          enabled: !_saving,
          decoration: InputDecoration(
            labelText: 'Texto de copyright personalizado ($loc)',
            hintText: 'Ej. © 2026 Mi Portfolio · Todos los derechos reservados',
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => _commitHeaderControllers(),
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          key: const Key('footer_show_sections_switch'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Mostrar enlaces rápidos a secciones'),
          value: _footerShowSections,
          onChanged: _saving
              ? null
              : (bool val) => setState(() => _footerShowSections = val),
        ),
        SwitchListTile(
          key: const Key('footer_show_powered_by_switch'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Mostrar "Creado con gcp-agentic-web-builder"'),
          value: _footerShowPoweredBy,
          onChanged: _saving
              ? null
              : (bool val) => setState(() => _footerShowPoweredBy = val),
        ),
        const Divider(height: 20),
        Text(
          'Enlaces personalizados (${_footerCustomLinks.length}/12)',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                key: const Key('footer_link_label_es_input'),
                controller: _footerLinkLabelEsCtrl,
                enabled: !_saving && _footerCustomLinks.length < 12,
                decoration: const InputDecoration(
                  labelText: 'Etiqueta ES',
                  hintText: 'GitHub',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const Key('footer_link_label_en_input'),
                controller: _footerLinkLabelEnCtrl,
                enabled: !_saving && _footerCustomLinks.length < 12,
                decoration: const InputDecoration(
                  labelText: 'Etiqueta EN',
                  hintText: 'GitHub',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                key: const Key('footer_link_url_input'),
                controller: _footerLinkUrlCtrl,
                enabled: !_saving && _footerCustomLinks.length < 12,
                decoration: const InputDecoration(
                  labelText: 'URL (https://, mailto:, #...)',
                  hintText: 'https://github.com/...',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _addFooterCustomLink(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              key: const Key('footer_add_link_button'),
              onPressed: _saving || _footerCustomLinks.length >= 12
                  ? null
                  : _addFooterCustomLink,
              icon: const Icon(Icons.add_link, size: 17),
              label: const Text('Añadir'),
            ),
          ],
        ),
        if (_footerCustomLinks.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          ..._footerCustomLinks.asMap().entries.map(
            (MapEntry<int, FooterLinkSpec> entry) {
              final int idx = entry.key;
              final FooterLinkSpec lnk = entry.value;
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const Icon(Icons.link, size: 17),
                title: Text('${lnk.labelEs} / ${lnk.labelEn}'),
                subtitle: Text(lnk.url, overflow: TextOverflow.ellipsis),
                trailing: IconButton(
                  tooltip: 'Eliminar enlace',
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: _saving
                      ? null
                      : () => setState(() => _footerCustomLinks.removeAt(idx)),
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildTextModeTab(PageBlockSpec blk) {
    if (blk.kind == PageBlockKind.sandboxIframe) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Este bloque es un iframe Sandbox aislado. Edita su contenido directamente en Modo Código.',
        ),
      );
    }
    if (_textSegments.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No se detectaron textos visibles editables en este bloque HTML (puede contener solo estilos, scripts o gráficos SVG). Usa Modo Código.',
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: _textSegments.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (BuildContext ctx, int idx) {
        final EditableHtmlTextSegment seg = _textSegments[idx];
        final TextEditingController? ctrl = _segmentCtrls[seg.index];
        final bool isMultiline = seg.tagName == 'p' ||
            seg.tagName == 'blockquote' ||
            seg.text.length > 80;
        return TextField(
          controller: ctrl,
          minLines: 1,
          maxLines: isMultiline ? null : 1,
          decoration: InputDecoration(
            labelText: '${seg.displayLabel} #${idx + 1}',
            isDense: true,
            border: const OutlineInputBorder(),
          ),
          onChanged: (String val) => _applySegmentEdit(seg.index, val),
        );
      },
    );
  }

  Widget _buildCodeModeTab(PageBlockSpec blk) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: <Widget>[
          Expanded(
            flex: 3,
            child: TextField(
              controller: _htmlCodeCtrl,
              maxLines: null,
              expands: true,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
              textAlignVertical: TextAlignVertical.top,
              decoration: InputDecoration(
                labelText: blk.kind == PageBlockKind.sandboxIframe
                    ? 'HTML Sandbox'
                    : 'HTML del bloque (${_activeLocale.toUpperCase()}) — saneado con nh3',
                border: const OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
              onChanged: (_) => _commitCurrentBlockToState(),
            ),
          ),
          if (blk.kind != PageBlockKind.sandboxIframe) ...<Widget>[
            const SizedBox(height: 10),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _cssCodeCtrl,
                maxLines: null,
                expands: true,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  labelText: 'CSS con ámbito ([data-awb-block="${blk.blockId}"])',
                  border: const OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
                onChanged: (_) => _commitCurrentBlockToState(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
