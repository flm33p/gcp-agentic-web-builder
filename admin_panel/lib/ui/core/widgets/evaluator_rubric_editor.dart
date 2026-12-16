import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';

/// Shared collapsible panel configuring live URL Markdown fetch and web search enrichment
/// for both Evaluator and RAG special sections.
class LiveWebSubmodulesExpansion extends StatelessWidget {
  const LiveWebSubmodulesExpansion({
    super.key,
    required this.sectionId,
    required this.config,
    required this.onChanged,
  });

  final String sectionId;
  final WebContextSubmodulesConfig config;
  final ValueChanged<WebContextSubmodulesConfig> onChanged;

  @override
  Widget build(BuildContext context) {
    final bool hasAny = config.enableUrlFetch || config.enableWebSearch;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        color: AdminColors.of(context).surfaceElevated.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: hasAny
              ? AdminColors.of(context).primary.withValues(alpha: 0.45)
              : AdminColors.of(context).border,
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: Key('live_web_submodules_tile_$sectionId'),
          initiallyExpanded: hasAny,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: Icon(
            Icons.travel_explore_outlined,
            size: 18,
            color: hasAny ? AdminColors.of(context).primary : AdminColors.of(context).textMuted,
          ),
          title: const Text(
            'Submódulos web en vivo (opcional)',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            hasAny
                ? 'Activos: ${config.enableUrlFetch ? "URL→MD " : ""}${config.enableWebSearch ? "Búsqueda web" : ""}'
                : 'Permite leer enlaces HTTPS seguros (markdown.new) o buscar datos faltantes en la web.',
            style: TextStyle(fontSize: 11, color: AdminColors.of(context).textMuted),
          ),
          children: <Widget>[
            SwitchListTile.adaptive(
              key: Key('web_submodule_url_fetch_$sectionId'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: config.enableUrlFetch,
              onChanged: (bool v) => onChanged(
                config.copyWith(enableUrlFetch: v),
              ),
              title: const Text(
                'Obtener Markdown seguro desde URL (markdown.new + anti-SSRF)',
                style: TextStyle(fontSize: 12),
              ),
            ),
            SwitchListTile.adaptive(
              key: Key('web_submodule_search_$sectionId'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: config.enableWebSearch,
              onChanged: (bool v) => onChanged(
                config.copyWith(enableWebSearch: v),
              ),
              title: const Text(
                'Buscar y completar información en la web (si faltan datos)',
                style: TextStyle(fontSize: 12),
              ),
            ),
            if (config.enableUrlFetch && config.enableWebSearch)
              SwitchListTile.adaptive(
                key: Key('web_submodule_completeness_$sectionId'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: config.completenessCheckEnabled,
                onChanged: (bool v) => onChanged(
                  config.copyWith(completenessCheckEnabled: v),
                ),
                title: const Text(
                  'Chequeo inteligente de completitud (System 1, 0 tokens salida)',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            const SizedBox(height: 6),
            TextFormField(
              key: Key('web_submodule_domains_$sectionId'),
              initialValue: config.allowedDomains.join(', '),
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Dominios permitidos (opcional)',
                hintText: 'ej. pccomponentes.com, amazon.es (vacío = cualquier web HTTPS pública)',
              ),
              onChanged: (String raw) {
                final List<String> domains = raw
                    .split(',')
                    .map((String s) => s.trim().toLowerCase())
                    .where((String s) => s.isNotEmpty)
                    .toList();
                onChanged(config.copyWith(allowedDomains: domains));
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Guided Evaluator configuration widget with Markdown rubric input, AI compilation button,
/// and editable criterion cards (component / alert / verdict).
class EvaluatorRubricEditor extends StatelessWidget {
  const EvaluatorRubricEditor({
    super.key,
    required this.sectionId,
    required this.config,
    required this.isCompiling,
    required this.onConfigChanged,
    required this.onCompileRubric,
  });

  final String sectionId;
  final EvaluatorSectionConfig config;
  final bool isCompiling;
  final ValueChanged<EvaluatorSectionConfig> onConfigChanged;
  final VoidCallback onCompileRubric;

  void _addManualCriterion() {
    int maxIdx = config.criteria.length;
    final Set<String> existingIds = <String>{};
    for (final EvaluatorCriterionSpec item in config.criteria) {
      final String id = item.question.questionId;
      existingIds.add(id);
      final RegExpMatch? m = RegExp(r'^criterio_(\d+)$').firstMatch(id);
      if (m != null) {
        final int? parsed = int.tryParse(m.group(1)!);
        if (parsed != null && parsed > maxIdx) {
          maxIdx = parsed;
        }
      }
    }
    int nextIdx = maxIdx + 1;
    while (existingIds.contains('criterio_$nextIdx')) {
      nextIdx++;
    }
    final EvaluatorCriterionSpec next = EvaluatorCriterionSpec(
      question: DecisionQuestionSpec(
        questionId: 'criterio_$nextIdx',
        type: DecisionQuestionType.score,
        criterionRole: DecisionCriterionRole.component,
        label: 'Criterio $nextIdx',
        titleEs: 'Nuevo criterio $nextIdx',
        titleEn: 'New criterion $nextIdx',
        weight: 1.0,
        instructions: 'Evaluar según la rúbrica configurada.',
        scoreCriteria: const <String>['Low', 'Mid', 'High'],
      ),
      weight: 1.0,
    );
    onConfigChanged(
      config.copyWith(
        criteria: <EvaluatorCriterionSpec>[...config.criteria, next],
      ),
    );
  }

  void _updateCriterionAt(int index, EvaluatorCriterionSpec updated) {
    final List<EvaluatorCriterionSpec> list =
        List<EvaluatorCriterionSpec>.from(config.criteria);
    list[index] = updated;
    onConfigChanged(config.copyWith(criteria: list));
  }

  void _removeCriterionAt(int index) {
    final List<EvaluatorCriterionSpec> list =
        List<EvaluatorCriterionSpec>.from(config.criteria)..removeAt(index);
    onConfigChanged(config.copyWith(criteria: list));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextFormField(
          key: Key('evaluator_rubric_md_$sectionId'),
          initialValue: config.rubricMarkdown.isNotEmpty
              ? config.rubricMarkdown
              : config.decisionsPrompt,
          minLines: 4,
          maxLines: 9,
          decoration: const InputDecoration(
            labelText: 'Rúbrica de evaluación (Markdown o texto libre)',
            hintText:
                'Describe componentes (Low/Mid/High), alertas (costes ocultos) y veredicto final...',
            alignLabelWithHint: true,
          ),
          onChanged: (String v) => onConfigChanged(
            config.copyWith(
              rubricMarkdown: v,
              decisionsPrompt: config.decisionsPrompt.isEmpty
                  ? (v.length > 220 ? v.substring(0, 220) : v)
                  : config.decisionsPrompt,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            ElevatedButton.icon(
              key: Key('evaluator_compile_btn_$sectionId'),
              onPressed: isCompiling ? null : onCompileRubric,
              icon: isCompiling
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome, size: 16),
              label: Text(
                isCompiling
                    ? 'Compilando criterios...'
                    : 'Compilar criterios desde rúbrica',
              ),
            ),
            OutlinedButton.icon(
              key: Key('evaluator_add_criterion_btn_$sectionId'),
              onPressed: _addManualCriterion,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('+ Añadir criterio manual'),
            ),
            Chip(
              visualDensity: VisualDensity.compact,
              label: Text(
                '${config.criteria.length} criterio(s)',
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
        if (config.criteria.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          ...List<Widget>.generate(config.criteria.length, (int i) {
            final EvaluatorCriterionSpec crit = config.criteria[i];
            final DecisionQuestionSpec q = crit.question;
            return Container(
              key: Key('evaluator_criterion_card_${sectionId}_$i'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AdminColors.of(context).surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AdminColors.of(context).border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        flex: 3,
                        child: TextFormField(
                          key: ValueKey<String>(
                            '${sectionId}_${q.questionId}_title',
                          ),
                          initialValue: q.titleEs ?? q.label ?? q.questionId,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Nombre visible',
                          ),
                          onChanged: (String val) {
                            _updateCriterionAt(
                              i,
                              crit.copyWith(
                                question: q.copyWith(
                                  titleEs: val,
                                  label: val,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<DecisionCriterionRole>(
                          isExpanded: true,
                          value: q.criterionRole,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Rol',
                          ),
                          items: const <DropdownMenuItem<DecisionCriterionRole>>[
                            DropdownMenuItem<DecisionCriterionRole>(
                              value: DecisionCriterionRole.component,
                              child: Text('Componente', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem<DecisionCriterionRole>(
                              value: DecisionCriterionRole.alert,
                              child: Text('Alerta', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem<DecisionCriterionRole>(
                              value: DecisionCriterionRole.verdict,
                              child: Text('Veredicto', overflow: TextOverflow.ellipsis),
                            ),
                          ],
                          onChanged: (DecisionCriterionRole? role) {
                            if (role == null) return;
                            final double nextW =
                                role == DecisionCriterionRole.component
                                    ? (crit.weight <= 0 ? 1.0 : crit.weight)
                                    : 0.0;
                            _updateCriterionAt(
                              i,
                              crit.copyWith(
                                weight: nextW,
                                question: q.copyWith(
                                  criterionRole: role,
                                  weight: nextW,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<DecisionQuestionType>(
                          isExpanded: true,
                          value: q.type,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Tipo',
                          ),
                          items: const <DropdownMenuItem<DecisionQuestionType>>[
                            DropdownMenuItem<DecisionQuestionType>(
                              value: DecisionQuestionType.score,
                              child: Text('score', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem<DecisionQuestionType>(
                              value: DecisionQuestionType.choice,
                              child: Text('choice', overflow: TextOverflow.ellipsis),
                            ),
                            DropdownMenuItem<DecisionQuestionType>(
                              value: DecisionQuestionType.noul,
                              child: Text('noul (Sí/No)', overflow: TextOverflow.ellipsis),
                            ),
                          ],
                          onChanged: (DecisionQuestionType? nextType) {
                            if (nextType == null) return;
                            _updateCriterionAt(
                              i,
                              crit.copyWith(
                                question: q.copyWith(
                                  type: nextType,
                                  scoreCriteria: nextType == DecisionQuestionType.score
                                      ? (q.scoreCriteria ?? const <String>['Low', 'Mid', 'High'])
                                      : q.scoreCriteria,
                                  choiceCriteria: nextType == DecisionQuestionType.choice
                                      ? (q.choiceCriteria ??
                                          const <String, String>{
                                            'opt_a': 'Opción A',
                                            'opt_b': 'Opción B',
                                          })
                                      : q.choiceCriteria,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 70,
                        child: TextFormField(
                          key: ValueKey<String>(
                            '${sectionId}_${q.questionId}_weight_${q.criterionRole.name}',
                          ),
                          initialValue: crit.weight.toStringAsFixed(1),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Peso',
                          ),
                          onChanged: (String raw) {
                            final double? parsed = double.tryParse(raw.trim());
                            if (parsed != null && parsed >= 0) {
                              _updateCriterionAt(
                                i,
                                crit.copyWith(
                                  weight: parsed,
                                  question: q.copyWith(weight: parsed),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      IconButton(
                        tooltip: 'Eliminar criterio',
                        icon: Icon(Icons.delete_outline,
                            size: 18, color: AdminColors.of(context).danger),
                        onPressed: () => _removeCriterionAt(i),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: ValueKey<String>(
                      '${sectionId}_${q.questionId}_instructions',
                    ),
                    initialValue: q.instructions,
                    minLines: 1,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Regla de evaluación del criterio',
                    ),
                    onChanged: (String v) {
                      _updateCriterionAt(
                        i,
                        crit.copyWith(question: q.copyWith(instructions: v)),
                      );
                    },
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}
