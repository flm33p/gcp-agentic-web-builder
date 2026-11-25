import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';
import '../utils/wcag_contrast.dart';
import 'admin_widgets.dart';

/// Modal dialog for creating custom WCAG AA-validated style themes manually or via AI.
class CustomStyleCreatorDialog extends StatefulWidget {
  const CustomStyleCreatorDialog({
    super.key,
    required this.onCreateManual,
    required this.onGenerateWithAi,
    this.creationConnections = const <InferenceConnectionItem>[],
  });

  final Future<CustomStyleTheme?> Function(CreateStyleRequest request)
      onCreateManual;
  final Future<GenerateStyleResponse?> Function(GenerateStyleRequest request)
      onGenerateWithAi;
  final List<InferenceConnectionItem> creationConnections;

  @override
  State<CustomStyleCreatorDialog> createState() =>
      _CustomStyleCreatorDialogState();
}

class _CustomStyleCreatorDialogState extends State<CustomStyleCreatorDialog> {
  bool _aiMode = false;
  StyleTheme _basePreset = StyleTheme.bento;
  String? _selectedConnectionId;
  int _borderRadiusPx = 12;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _aiPromptController = TextEditingController();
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

  bool _generating = false;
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
          _aiMode = false;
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
        parseHexColor(controller.text) ?? AdminColors.surfaceTrack;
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
                border: Border.all(color: AdminColors.border),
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
      title: const Row(
        children: <Widget>[
          Icon(Icons.palette_outlined, color: AdminColors.accent),
          SizedBox(width: 8),
          Expanded(child: Text('Nuevo Estilo Visual (WCAG AA)')),
        ],
      ),
      content: SizedBox(
        width: 780,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AdminSegmentedBar<bool>(
                selected: _aiMode,
                onChanged: (bool ai) => setState(() => _aiMode = ai),
                options: const <({bool value, String label, Key? key})>[
                  (
                    value: false,
                    label: 'Manual (Tokens & Hex)',
                    key: Key('style_creator_mode_manual'),
                  ),
                  (
                    value: true,
                    label: 'Asistido con IA',
                    key: Key('style_creator_mode_ai'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_errorMessage != null) ...<Widget>[
                AdminStatusBanner(
                  message: _errorMessage!,
                  color: AdminColors.danger,
                  icon: Icons.error_outline,
                ),
                const SizedBox(height: 10),
              ],
              if (_aiInfoMessage != null) ...<Widget>[
                AdminStatusBanner(
                  message: _aiInfoMessage!,
                  color: AdminColors.accent,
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
              if (_aiMode) ...<Widget>[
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
                const SizedBox(height: 10),
                AdminAccentFrame(
                  borderColor: violations.isEmpty
                      ? AdminColors.accent
                      : AdminColors.danger,
                  backgroundColor: AdminColors.surfaceElevated,
                  padding: const EdgeInsets.all(12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      AdminTagChip(
                        label:
                            'Texto/Fondo: ${(ratios['text_on_background'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['text_on_background'] ?? 0) >= 4.5
                            ? AdminColors.accent
                            : AdminColors.danger,
                      ),
                      AdminTagChip(
                        label:
                            'Texto/Card: ${(ratios['text_on_surface'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['text_on_surface'] ?? 0) >= 4.5
                            ? AdminColors.accent
                            : AdminColors.danger,
                      ),
                      AdminTagChip(
                        label:
                            'Botón Activo: ${(ratios['active_text_on_active_bg'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['active_text_on_active_bg'] ?? 0) >= 4.5
                            ? AdminColors.accent
                            : AdminColors.danger,
                      ),
                      AdminTagChip(
                        label:
                            'Secundario: ${(ratios['muted_on_background'] ?? 0).toStringAsFixed(1)}:1',
                        color: (ratios['muted_on_background'] ?? 0) >= 3.0
                            ? AdminColors.accent
                            : AdminColors.danger,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving || _generating
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        if (!_aiMode)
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
