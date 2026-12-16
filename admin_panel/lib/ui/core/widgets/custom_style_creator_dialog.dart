import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';
import '../utils/picked_local_file.dart';
import '../utils/wcag_contrast.dart';
import '../utils/web_file_picker.dart';
import 'admin_widgets.dart';

enum _StyleCreatorMode { manual, ai, designMd }

/// Modal dialog for creating custom WCAG AA-validated style themes manually, via AI, or by importing DESIGN.md.
class CustomStyleCreatorDialog extends StatefulWidget {
  const CustomStyleCreatorDialog({
    super.key,
    required this.onCreateManual,
    required this.onGenerateWithAi,
    this.onParseDesignMd,
    this.creationConnections = const <InferenceConnectionItem>[],
  });

  final Future<CustomStyleTheme?> Function(CreateStyleRequest request)
      onCreateManual;
  final Future<GenerateStyleResponse?> Function(GenerateStyleRequest request)
      onGenerateWithAi;
  final Future<ParseDesignMdResponse?> Function(
    String rawMarkdown,
    StyleTheme baseTheme,
  )? onParseDesignMd;
  final List<InferenceConnectionItem> creationConnections;

  @override
  State<CustomStyleCreatorDialog> createState() =>
      _CustomStyleCreatorDialogState();
}

class _CustomStyleCreatorDialogState extends State<CustomStyleCreatorDialog> {
  _StyleCreatorMode _mode = _StyleCreatorMode.manual;
  StyleTheme _basePreset = StyleTheme.bento;
  String? _selectedConnectionId;
  int _borderRadiusPx = 12;

  String? _importedDesignMd;
  Map<String, String> _importedCssVars = <String, String>{};

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _aiPromptController = TextEditingController();
  final TextEditingController _designMdController = TextEditingController();
  final TextEditingController _primaryController =
      TextEditingController(text: '#635BFF');
  final TextEditingController _accentController =
      TextEditingController(text: '#2DD4BF');
  final TextEditingController _bgController =
      TextEditingController(text: '#0B0F19');
  final TextEditingController _surfaceController =
      TextEditingController(text: '#151C2E');
  final TextEditingController _textController =
      TextEditingController(text: '#F8FAFC');
  final TextEditingController _mutedController =
      TextEditingController(text: '#94A3B8');
  final TextEditingController _activeBgController =
      TextEditingController(text: '#635BFF');
  final TextEditingController _activeTextController =
      TextEditingController(text: '#FFFFFF');
  final TextEditingController _fontHeadingController =
      TextEditingController(text: 'Space Grotesk');
  final TextEditingController _fontBodyController =
      TextEditingController(text: 'Inter');

  static const List<String> _selfHostedFontOptions = <String>[
    'Inter',
    'Plus Jakarta Sans',
    'Space Grotesk',
    'JetBrains Mono',
    'Manrope',
    'Source Sans 3',
    'DM Sans',
    'Outfit',
    'Fira Code',
    'Playfair Display',
    'Lora',
    'IBM Plex Sans',
  ];

  bool _generating = false;
  bool _parsingDesignMd = false;
  bool _saving = false;
  String? _errorMessage;
  String? _aiInfoMessage;

  @override
  void initState() {
    super.initState();
    if (widget.creationConnections.isNotEmpty) {
      _selectedConnectionId = widget.creationConnections.first.connectionId;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _aiPromptController.dispose();
    _designMdController.dispose();
    _primaryController.dispose();
    _accentController.dispose();
    _bgController.dispose();
    _surfaceController.dispose();
    _textController.dispose();
    _mutedController.dispose();
    _activeBgController.dispose();
    _activeTextController.dispose();
    _fontHeadingController.dispose();
    _fontBodyController.dispose();
    super.dispose();
  }

  void _applyDesignTokens(DesignTokens tokens) {
    _basePreset = tokens.theme;
    _primaryController.text = tokens.primaryColor;
    _accentController.text = tokens.accentColor;
    _bgController.text = tokens.backgroundColor;
    _surfaceController.text = tokens.surfaceColor;
    _textController.text = tokens.textColor;
    _mutedController.text = tokens.mutedColor;
    _activeBgController.text = tokens.activeBgColor;
    _activeTextController.text = tokens.activeTextColor;
    _fontHeadingController.text = tokens.fontHeading;
    _fontBodyController.text = tokens.fontBody;
    _borderRadiusPx = tokens.borderRadiusPx;
    if (tokens.customDesignMd != null && tokens.customDesignMd!.trim().isNotEmpty) {
      _importedDesignMd = tokens.customDesignMd!.trim();
    }
    if (tokens.customCssVars.isNotEmpty) {
      _importedCssVars = Map<String, String>.from(tokens.customCssVars);
    }
  }

  Future<void> _pickDesignMdFile() async {
    final List<PickedLocalFile> files = await pickLocalFiles(
      accept: '.md,.txt,.css',
      multiple: false,
    );
    if (files.isEmpty) {
      return;
    }
    final String content = utf8.decode(files.first.bytes, allowMalformed: true);
    setState(() {
      _designMdController.text = content;
    });
  }

  Future<void> _handleParseDesignMd() async {
    final String raw = _designMdController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _errorMessage = 'Pega o carga un archivo DESIGN.md o CSS antes de importar.';
      });
      return;
    }
    setState(() {
      _parsingDesignMd = true;
      _errorMessage = null;
      _aiInfoMessage = null;
    });
    try {
      if (widget.onParseDesignMd != null) {
        final ParseDesignMdResponse? resp =
            await widget.onParseDesignMd!(raw, _basePreset);
        if (resp != null && mounted) {
          setState(() {
            _importedDesignMd = resp.designTokens.customDesignMd ?? raw;
            _importedCssVars =
                Map<String, String>.from(resp.designTokens.customCssVars);
            _applyDesignTokens(resp.designTokens);
            _mode = _StyleCreatorMode.manual;
            _aiInfoMessage =
                'DESIGN.md importado (${resp.extractedVarsCount} tokens/variables detectados). '
                'Revisa los valores, asigna un nombre y pulsa Guardar Estilo.'
                '${resp.warnings.isNotEmpty ? ' · Aviso: ${resp.warnings.join('; ')}' : ''}';
          });
          return;
        }
      }
      if (mounted) {
        setState(() {
          _importedDesignMd = raw;
          _mode = _StyleCreatorMode.manual;
          _aiInfoMessage =
              'Contenido DESIGN.md guardado junto al estilo. Ajusta los colores si lo necesitas y pulsa Guardar Estilo.';
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() => _errorMessage = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _parsingDesignMd = false);
      }
    }
  }

  void _autoFixContrast() {
    final ({String textColor, String mutedTextColor, String activeTextColor})
        fixed = autoFixPaletteForWcagAa(
      backgroundColor: _bgController.text,
      surfaceColor: _surfaceController.text,
      activeBgColor: _activeBgController.text,
      textColor: _textController.text,
      mutedTextColor: _mutedController.text,
      activeTextColor: _activeTextController.text,
    );
    setState(() {
      _textController.text = fixed.textColor;
      _mutedController.text = fixed.mutedTextColor;
      _activeTextController.text = fixed.activeTextColor;
      _errorMessage = null;
      _aiInfoMessage = 'Colores de texto ajustados automáticamente para cumplir WCAG AA.';
    });
  }

  void _applyGeneratedStyle(CustomStyleTheme style) {
    if (_nameController.text.trim().isEmpty) {
      _nameController.text = style.name;
    }
    _descController.text = style.description;
    _basePreset = style.basePreset;
    _primaryController.text = style.primaryColor;
    _accentController.text = style.accentColor;
    _bgController.text = style.backgroundColor;
    _surfaceController.text = style.surfaceColor;
    _textController.text = style.textColor;
    _mutedController.text = style.mutedTextColor;
    _activeBgController.text = style.activeBgColor;
    _activeTextController.text = style.activeTextColor;
    _fontHeadingController.text = style.fontHeading;
    _fontBodyController.text = style.fontBody;
    _borderRadiusPx = style.borderRadiusPx;
  }

  Future<void> _handleGenerateAi() async {
    final String name = _nameController.text.trim().isEmpty
        ? 'Estilo IA Personalizado'
        : _nameController.text.trim();
    final String prompt = _aiPromptController.text.trim();
    if (prompt.isEmpty) {
      setState(() {
        _errorMessage = 'Describe la dirección visual deseada antes de generar con IA.';
      });
      return;
    }
    setState(() {
      _generating = true;
      _errorMessage = null;
      _aiInfoMessage = null;
    });
    try {
      final GenerateStyleResponse? resp = await widget.onGenerateWithAi(
        GenerateStyleRequest(
          name: name,
          prompt: prompt,
          basePreset: _basePreset,
          connectionId: _selectedConnectionId,
          saveImmediately: false,
        ),
      );
      if (resp != null && mounted) {
        setState(() {
          _applyGeneratedStyle(resp.style);
          _mode = _StyleCreatorMode.manual;
          _aiInfoMessage =
              'Paleta "${resp.style.name}" generada con contraste WCAG AA verificado (${resp.repairAttempted ? "auto-reparada" : "directa"}). Revisa los tokens y pulsa Guardar Estilo.';
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() => _errorMessage = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _generating = false);
      }
    }
  }

  Future<void> _handleSave() async {
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = 'El nombre del estilo es obligatorio.');
      return;
    }
    final List<String> violations = wcagViolationsForColors(
      backgroundColor: _bgController.text,
      surfaceColor: _surfaceController.text,
      textColor: _textController.text,
      mutedTextColor: _mutedController.text,
      activeBgColor: _activeBgController.text,
      activeTextColor: _activeTextController.text,
    );
    if (violations.isNotEmpty) {
      setState(() {
        _errorMessage =
            'Contraste insuficiente (WCAG AA): ${violations.join(" · ")}';
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      final CustomStyleTheme? created = await widget.onCreateManual(
        CreateStyleRequest(
          name: name,
          description: _descController.text.trim(),
          basePreset: _basePreset,
          primaryColor: _primaryController.text.trim().toUpperCase(),
          accentColor: _accentController.text.trim().toUpperCase(),
          backgroundColor: _bgController.text.trim().toUpperCase(),
          surfaceColor: _surfaceController.text.trim().toUpperCase(),
          textColor: _textController.text.trim().toUpperCase(),
          mutedTextColor: _mutedController.text.trim().toUpperCase(),
          activeBgColor: _activeBgController.text.trim().toUpperCase(),
          activeTextColor: _activeTextController.text.trim().toUpperCase(),
          fontHeading: _fontHeadingController.text.trim().isEmpty
              ? 'Inter'
              : _fontHeadingController.text.trim(),
          fontBody: _fontBodyController.text.trim().isEmpty
              ? 'Inter'
              : _fontBodyController.text.trim(),
          borderRadiusPx: _borderRadiusPx,
          customDesignMd: _importedDesignMd,
          customCssVars: _importedCssVars,
        ),
      );
      if (created != null && mounted) {
        Navigator.of(context).pop(created);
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

  Widget _buildHexField(String label, TextEditingController controller) {
    final Color swatch =
        parseHexColor(controller.text) ?? AdminColors.of(context).surfaceTrack;
    return SizedBox(
      width: 175,
      child: TextField(
        controller: controller,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          hintText: '#RRGGBB',
          prefixIcon: Padding(
            padding: const EdgeInsets.all(10),
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: swatch,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AdminColors.of(context).border),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, double> ratios = evaluateStyleContrast(
      backgroundColor: _bgController.text,
      surfaceColor: _surfaceController.text,
      textColor: _textController.text,
      mutedTextColor: _mutedController.text,
      activeBgColor: _activeBgController.text,
      activeTextColor: _activeTextController.text,
    );
    final List<String> violations = wcagViolationsForColors(
      backgroundColor: _bgController.text,
      surfaceColor: _surfaceController.text,
      textColor: _textController.text,
      mutedTextColor: _mutedController.text,
      activeBgColor: _activeBgController.text,
      activeTextColor: _activeTextController.text,
    );

    return AlertDialog(
      key: const Key('custom_style_creator_dialog'),
      title: Row(
        children: <Widget>[
          Icon(Icons.palette_outlined, color: AdminColors.of(context).accent),
          const SizedBox(width: 8),
          const Expanded(child: Text('Nuevo Estilo Visual (WCAG AA)')),
        ],
      ),
      content: SizedBox(
        width: 780,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AdminSegmentedBar<_StyleCreatorMode>(
                selected: _mode,
                onChanged: (_StyleCreatorMode next) =>
                    setState(() => _mode = next),
                options: const <({_StyleCreatorMode value, String label, Key? key})>[
                  (
                    value: _StyleCreatorMode.manual,
                    label: 'Manual (Tokens & Hex)',
                    key: Key('style_creator_mode_manual'),
                  ),
                  (
                    value: _StyleCreatorMode.ai,
                    label: 'Asistido con IA',
                    key: Key('style_creator_mode_ai'),
                  ),
                  (
                    value: _StyleCreatorMode.designMd,
                    label: 'Importar DESIGN.md',
                    key: Key('style_creator_mode_design_md'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_errorMessage != null) ...<Widget>[
                AdminStatusBanner(
                  message: _errorMessage!,
                  color: AdminColors.of(context).danger,
                  icon: Icons.error_outline,
                ),
                const SizedBox(height: 10),
              ],
              if (_aiInfoMessage != null) ...<Widget>[
                AdminStatusBanner(
                  message: _aiInfoMessage!,
                  color: AdminColors.of(context).accent,
                  icon: Icons.auto_awesome,
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const Key('style_name_input'),
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Nombre del Estilo (obligatorio)',
                        hintText: 'ej. Editorial Cobalto',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AdminLabeledDropdown<StyleTheme>(
                      labelText: 'Base Preset',
                      value: _basePreset,
                      items: StyleTheme.values
                          .map(
                            (StyleTheme t) => DropdownMenuItem<StyleTheme>(
                              value: t,
                              child: Text(t.value),
                            ),
                          )
                          .toList(),
                      onChanged: (StyleTheme? next) {
                        if (next != null) {
                          setState(() => _basePreset = next);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_mode == _StyleCreatorMode.ai) ...<Widget>[
                if (widget.creationConnections.isNotEmpty) ...<Widget>[
                  AdminLabeledDropdown<String?>(
                    labelText: 'Conexión de Creación para diseñar paleta',
                    value: _selectedConnectionId,
                    items: widget.creationConnections
                        .map(
                          (InferenceConnectionItem c) =>
                              DropdownMenuItem<String?>(
                            value: c.connectionId,
                            child: Text('${c.name} · ${c.modelName}'),
                          ),
                        )
                        .toList(),
                    onChanged: (String? v) =>
                        setState(() => _selectedConnectionId = v),
                  ),
                  const SizedBox(height: 10),
                ],
                AdminExpandableTextField(
                  fieldKey: const Key('style_ai_prompt_input'),
                  controller: _aiPromptController,
                  labelText: 'Describe la estética, atmósfera y paleta deseada',
                  hintText:
                      'ej. Estilo editorial minimalista en tonos azul noche con acentos ámbar cálidos y tipografía técnica limpia...',
                  minLines: 4,
                  maxLines: 8,
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const Key('style_ai_generate_button'),
                    onPressed: _generating ? null : _handleGenerateAi,
                    icon: _generating
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome, size: 17),
                    label: Text(
                      _generating
                          ? 'Generando paleta WCAG AA...'
                          : 'Generar Paleta con IA',
                    ),
                  ),
                ),
              ] else if (_mode == _StyleCreatorMode.designMd) ...<Widget>[
                Text(
                  'Pega tokens de diseño Markdown (DESIGN.md) o variables CSS (:root { --awb-* }) y los convertiremos en un estilo editable reutilizable (0 tokens).',
                  style: TextStyle(color: AdminColors.of(context).textMuted, fontSize: 12.5),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('design_md_textfield'),
                  controller: _designMdController,
                  minLines: 5,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    labelText: 'DESIGN.md o CSS (:root)',
                    hintText:
                        ':root { --awb-primary: #3B82F6; --awb-bg: #0B0F19; --awb-radius: 12px; }',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      key: const Key('pick_design_md_button'),
                      onPressed: _parsingDesignMd ? null : _pickDesignMdFile,
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('Cargar .md / .css'),
                    ),
                    FilledButton.icon(
                      key: const Key('apply_design_md_button'),
                      onPressed: _parsingDesignMd ? null : _handleParseDesignMd,
                      icon: _parsingDesignMd
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_fix_high_outlined, size: 16),
                      label: const Text('Importar al Editor Manual (0 tokens)'),
                    ),
                  ],
                ),
              ] else ...<Widget>[
                TextField(
                  controller: _descController,
                  decoration: const InputDecoration(
                    labelText: 'Descripción breve (opcional)',
                    hintText: 'Uso recomendado o notas de marca',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    _buildHexField('Primary', _primaryController),
                    _buildHexField('Accent', _accentController),
                    _buildHexField('Background', _bgController),
                    _buildHexField('Surface', _surfaceController),
                    _buildHexField('Text', _textController),
                    _buildHexField('Muted Text', _mutedController),
                    _buildHexField('Active BG', _activeBgController),
                    _buildHexField('Active Text', _activeTextController),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _fontHeadingController,
                        decoration: const InputDecoration(
                          labelText: 'Fuente Títulos',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _fontBodyController,
                        decoration: const InputDecoration(
                          labelText: 'Fuente Cuerpo',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Radio bordes: $_borderRadiusPx px',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Slider(
                            value: _borderRadiusPx.toDouble(),
                            min: 0,
                            max: 32,
                            divisions: 16,
                            onChanged: (double v) =>
                                setState(() => _borderRadiusPx = v.round()),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Fuentes autoalojadas (0 peticiones externas a Google Fonts):',
                  style: TextStyle(fontSize: 11, color: AdminColors.of(context).textMuted),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _selfHostedFontOptions.map((String fontName) {
                    return ActionChip(
                      label: Text(fontName, style: const TextStyle(fontSize: 11)),
                      onPressed: () {
                        setState(() {
                          _fontHeadingController.text = fontName;
                          if (_fontBodyController.text.trim().isEmpty) {
                            _fontBodyController.text = 'Inter';
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                AdminAccentFrame(
                  borderColor: violations.isEmpty
                      ? AdminColors.of(context).accent
                      : AdminColors.of(context).danger,
                  backgroundColor: AdminColors.of(context).surfaceElevated,
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      AdminTagChip(
                        label:
                            'Texto/Fondo: ${(ratios['text_on_background'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['text_on_background'] ?? 0) >= 4.5
                            ? AdminColors.of(context).accent
                            : AdminColors.of(context).danger,
                      ),
                      AdminTagChip(
                        label:
                            'Texto/Card: ${(ratios['text_on_surface'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['text_on_surface'] ?? 0) >= 4.5
                            ? AdminColors.of(context).accent
                            : AdminColors.of(context).danger,
                      ),
                      AdminTagChip(
                        label:
                            'Botón Activo: ${(ratios['active_text_on_active_bg'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['active_text_on_active_bg'] ?? 0) >= 4.5
                            ? AdminColors.of(context).accent
                            : AdminColors.of(context).danger,
                      ),
                      AdminTagChip(
                        label:
                            'Secundario: ${(ratios['muted_on_background'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['muted_on_background'] ?? 0) >= 3.0
                            ? AdminColors.of(context).accent
                            : AdminColors.of(context).danger,
                      ),
                    ],
                  ),
                ),
                if (violations.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const Key('style_auto_fix_wcag_button'),
                      onPressed: _autoFixContrast,
                      icon: const Icon(Icons.contrast, size: 16),
                      label: const Text('Auto-ajustar contraste WCAG AA'),
                    ),
                  ),
                ],
                if (_importedDesignMd != null &&
                    _importedDesignMd!.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  AdminTagChip(
                    label:
                        'Incluye DESIGN.md (${_importedCssVars.length} vars CSS)',
                    color: AdminColors.of(context).accent,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving || _generating || _parsingDesignMd
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        if (_mode == _StyleCreatorMode.manual)
          FilledButton.icon(
            key: const Key('style_save_button'),
            onPressed: _saving ? null : _handleSave,
            icon: _saving
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined, size: 17),
            label: const Text('Guardar Estilo'),
          ),
      ],
    );
  }
}
