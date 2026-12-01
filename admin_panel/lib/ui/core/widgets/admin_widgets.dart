import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';
import '../theme/admin_theme.dart';

/// Human-readable label for supported deployment topologies (`gcp_primary` / `hybrid_load_balanced`).
String deploymentTargetDisplayName(DeploymentTarget target) {
  return switch (target) {
    DeploymentTarget.gcpPrimary => 'GCP Primary (Cloud Run /sites/<id>)',
    DeploymentTarget.hybridLoadBalanced =>
      'Load Balancer Híbrido (GCP + Cloudflare)',
  };
}

/// Wide, multi-line LLM instructions input with an expand-to-dialog editor.
class AdminExpandableTextField extends StatefulWidget {
  const AdminExpandableTextField({
    super.key,
    this.fieldKey,
    this.expandButtonKey,
    this.controller,
    this.initialValue = '',
    this.syncKey,
    required this.labelText,
    this.hintText,
    this.helperText,
    this.minLines = 4,
    this.maxLines = 10,
    this.maxLength,
    this.onChanged,
  });

  final Key? fieldKey;
  final Key? expandButtonKey;
  final TextEditingController? controller;
  final String initialValue;
  final String? syncKey;
  final String labelText;
  final String? hintText;
  final String? helperText;
  final int minLines;
  final int maxLines;
  final int? maxLength;
  final ValueChanged<String>? onChanged;

  @override
  State<AdminExpandableTextField> createState() =>
      _AdminExpandableTextFieldState();
}

class _AdminExpandableTextFieldState extends State<AdminExpandableTextField> {
  TextEditingController? _internalController;

  TextEditingController get _effectiveController =>
      widget.controller ?? _internalController!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _internalController = TextEditingController(text: widget.initialValue);
    }
  }

  @override
  void didUpdateWidget(covariant AdminExpandableTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == null) {
      _internalController ??= TextEditingController(text: widget.initialValue);
      if (oldWidget.syncKey != widget.syncKey ||
          (oldWidget.initialValue != widget.initialValue &&
              _internalController!.text != widget.initialValue)) {
        _internalController!.text = widget.initialValue;
      }
    }
  }

  @override
  void dispose() {
    _internalController?.dispose();
    super.dispose();
  }

  Future<void> _openExpandedEditor() async {
    final TextEditingController modalController = TextEditingController(
      text: _effectiveController.text,
    );
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Row(
            children: <Widget>[
              const Icon(Icons.edit_note_outlined, color: AdminColors.primarySoft),
              const SizedBox(width: 8),
              Expanded(child: Text(widget.labelText)),
            ],
          ),
          content: SizedBox(
            width: 820,
            child: SingleChildScrollView(
              child: TextField(
                controller: modalController,
                autofocus: true,
                minLines: 14,
                maxLines: 22,
                maxLength: widget.maxLength,
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  helperText: widget.helperText,
                  alignLabelWithHint: true,
                ),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(modalController.text),
              icon: const Icon(Icons.check, size: 16),
              label: const Text('Aplicar'),
            ),
          ],
        );
      },
    );
    modalController.dispose();
    if (result != null && mounted) {
      _effectiveController.text = result;
      _effectiveController.selection = TextSelection.collapsed(
        offset: result.length,
      );
      widget.onChanged?.call(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                widget.labelText,
                style: const TextStyle(
                  color: AdminColors.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton.icon(
              key: widget.expandButtonKey,
              onPressed: _openExpandedEditor,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              ),
              icon: const Icon(Icons.open_in_full, size: 14),
              label: const Text('Ampliar', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        TextField(
          key: widget.fieldKey,
          controller: _effectiveController,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          maxLength: widget.maxLength,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
            hintText: widget.hintText,
            helperText: widget.helperText,
            alignLabelWithHint: true,
          ),
          onChanged: widget.onChanged,
        ),
      ],
    );
  }
}

/// Cross-version safe labeled dropdown using InputDecorator + DropdownButton.
class AdminLabeledDropdown<T> extends StatelessWidget {
  const AdminLabeledDropdown({
    super.key,
    required this.labelText,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String labelText;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: labelText,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: AdminColors.surfaceElevated,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// Severity levels for contextual block feedback banners.
enum FeedbackSeverity {
  info,
  success,
  warning,
  error,
}

/// Immutable feedback message scoped to a specific UI block or action area.
class BlockFeedback {
  const BlockFeedback({
    required this.message,
    required this.severity,
  });

  final String message;
  final FeedbackSeverity severity;
}

/// Reusable alert banner for success, warning, or error states.
class AdminStatusBanner extends StatelessWidget {
  const AdminStatusBanner({
    super.key,
    required this.message,
    this.color = AdminColors.accent,
    this.icon = Icons.info_outline,
    this.trailing,
    this.onDismiss,
  });

  final String message;
  final Color color;
  final IconData icon;
  final Widget? trailing;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 12),
            trailing!,
          ],
          if (onDismiss != null) ...<Widget>[
            const SizedBox(width: 6),
            IconButton(
              icon: Icon(Icons.close, size: 16, color: color),
              tooltip: 'Cerrar',
              onPressed: onDismiss,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
          ],
        ],
      ),
    );
  }
}

/// Renders a [BlockFeedback] message directly below the block that produced it.
class ContextualFeedbackBanner extends StatelessWidget {
  const ContextualFeedbackBanner({
    super.key,
    required this.feedback,
    this.onDismiss,
    this.trailing,
  });

  final BlockFeedback feedback;
  final VoidCallback? onDismiss;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (feedback.severity) {
      FeedbackSeverity.success => (AdminColors.accent, Icons.check_circle_outline),
      FeedbackSeverity.warning => (AdminColors.warning, Icons.warning_amber_rounded),
      FeedbackSeverity.error => (AdminColors.danger, Icons.error_outline),
      FeedbackSeverity.info => (AdminColors.primarySoft, Icons.info_outline),
    };
    return AdminStatusBanner(
      message: feedback.message,
      color: color,
      icon: icon,
      trailing: trailing,
      onDismiss: onDismiss,
    );
  }
}

/// Dark Obsidian Studio backdrop with an original geometric vector watermark.
class AdminStudioBackdrop extends StatelessWidget {
  const AdminStudioBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: AdminColors.background),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _StudioWatermarkPainter(),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _StudioWatermarkPainter extends CustomPainter {
  const _StudioWatermarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width * 0.56;
    final double cy = size.height * 0.52;
    final double radius = (size.shortestSide * 0.42).clamp(180.0, 420.0);

    final Paint strokePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.032)
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * 0.11
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final Path outerPrism = Path()
      ..moveTo(cx, cy - radius * 0.85)
      ..lineTo(cx + radius * 0.78, cy + radius * 0.55)
      ..lineTo(cx - radius * 0.78, cy + radius * 0.55)
      ..close();
    canvas.drawPath(outerPrism, strokePaint);

    final Path crossBeam = Path()
      ..moveTo(cx - radius * 0.42, cy + radius * 0.12)
      ..lineTo(cx, cy - radius * 0.25)
      ..lineTo(cx + radius * 0.42, cy + radius * 0.12);
    canvas.drawPath(crossBeam, strokePaint);

    final Paint accentPaint = Paint()
      ..color = AdminColors.primary.withValues(alpha: 0.045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(Offset(cx, cy), radius * 1.04, accentPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Brand mark rendered in the sidebar header and login card.
class AdminBrandMark extends StatelessWidget {
  const AdminBrandMark({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[AdminColors.primary, Color(0xFF4338CA)],
            ),
            border: Border.all(
              color: AdminColors.primarySoft.withValues(alpha: 0.45),
            ),
          ),
          child: const Icon(
            Icons.hexagon_outlined,
            size: 18,
            color: Colors.white,
          ),
        ),
        if (!compact) ...<Widget>[
          const SizedBox(width: 10),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'AI Web Studio',
                style: TextStyle(
                  color: AdminColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.1,
                ),
              ),
              Text(
                'Control Plane · \$0/mes',
                style: TextStyle(
                  color: AdminColors.textMuted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Clean top header for each Control Plane workspace page.
class AdminPageHeader extends StatelessWidget {
  const AdminPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.badges = const <Widget>[],
    this.actions = const <Widget>[],
  });

  final String title;
  final String subtitle;
  final List<Widget> badges;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AdminColors.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    ...badges,
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AdminColors.textMuted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
        ],
      ),
    );
  }
}

/// Structured Obsidian card with clean header, optional counter, and hairline divider.
class AdminSectionCard extends StatelessWidget {
  const AdminSectionCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor = AdminColors.primarySoft,
    this.countBadge,
    this.headerTrailing,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color iconColor;
  final String? countBadge;
  final Widget? headerTrailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (icon != null) ...<Widget>[
                        Icon(icon, color: iconColor, size: 19),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AdminColors.textPrimary,
                          ),
                        ),
                      ),
                      if (countBadge != null) ...<Widget>[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AdminColors.surfaceTrack,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AdminColors.border),
                          ),
                          child: Text(
                            countBadge!,
                            style: const TextStyle(
                              color: AdminColors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (headerTrailing != null) headerTrailing!,
                ],
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 5),
              Text(
                subtitle!,
                style: const TextStyle(color: AdminColors.textMuted, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

/// Indigo-framed highlight container modeled after modern SaaS plan/seat spotlight cards.
class AdminAccentFrame extends StatelessWidget {
  const AdminAccentFrame({
    super.key,
    required this.child,
    this.borderColor = AdminColors.primary,
    this.backgroundColor = AdminColors.surfaceHighlight,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final Color borderColor;
  final Color backgroundColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.25),
      ),
      child: child,
    );
  }
}

/// Dark segmented pill switch (e.g., "Todos | Activos | Mantenimiento").
class AdminSegmentedBar<T> extends StatelessWidget {
  const AdminSegmentedBar({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<({T value, String label, Key? key})> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AdminColors.surfaceTrack,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AdminColors.borderSubtle),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: options.map((({T value, String label, Key? key}) opt) {
          final bool active = opt.value == selected;
          return Material(
            key: opt.key,
            color: active ? AdminColors.background : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            child: InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: () => onChanged(opt.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Text(
                  opt.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? AdminColors.textPrimary : AdminColors.textMuted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Deterministic circular initials avatar for sites, plans, and admin identity.
class AdminInitialsAvatar extends StatelessWidget {
  const AdminInitialsAvatar({
    super.key,
    required this.label,
    this.size = 36,
    this.colorOverride,
  });

  final String label;
  final double size;
  final Color? colorOverride;

  static const List<Color> _palette = <Color>[
    Color(0xFFE07A5F),
    Color(0xFF635BFF),
    Color(0xFF2DD4BF),
    Color(0xFF38BDF8),
    Color(0xFFF09A59),
  ];

  String _computeInitials(String raw) {
    final List<String> parts = raw
        .trim()
        .split(RegExp(r'[\s\-_@.]+'))
        .where((String s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'AW';
    }
    if (parts.length == 1) {
      final String word = parts.first;
      return word.length >= 2
          ? word.substring(0, 2).toUpperCase()
          : word.toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final Color bg = colorOverride ??
        _palette[label.codeUnits.fold<int>(0, (int a, int b) => a + b) % _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
      ),
      child: Text(
        _computeInitials(label),
        style: TextStyle(
          color: bg.computeLuminance() > 0.5 ? const Color(0xFF0B1117) : Colors.white,
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Compact square coral-red destructive icon button matching modern dark UI lists.
class AdminDangerIconButton extends StatelessWidget {
  const AdminDangerIconButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
    this.icon = Icons.close,
  });

  final VoidCallback? onPressed;
  final String tooltip;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: onPressed == null
            ? AdminColors.surfaceElevated
            : AdminColors.danger,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onPressed,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              icon,
              size: 16,
              color: onPressed == null ? AdminColors.textMuted : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// Controller for secret inputs that renders bullets (`\u2022`) in a normal
/// `<input type="text">` instead of `obscureText: true` (`<input type="password">`)
/// so browsers never prompt to save API keys or bot tokens as login passwords.
class MaskedSecretController extends TextEditingController {
  MaskedSecretController({super.text});

  bool _obscured = true;

  bool get isObscured => _obscured;

  void toggleObscured() {
    _obscured = !_obscured;
    notifyListeners();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (!_obscured || value.text.isEmpty) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      style: style,
      text: '\u2022' * value.text.length,
    );
  }
}

/// Secret input field using [MaskedSecretController] with `obscureText: false`
/// and `autofillHints: null` to avoid browser password-manager popups on Web.
class AdminSecretTextField extends StatelessWidget {
  const AdminSecretTextField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.labelText,
    this.hintText,
    this.helperText,
    this.onChanged,
    this.onSubmitted,
  });

  final Key? fieldKey;
  final MaskedSecretController controller;
  final String labelText;
  final String? hintText;
  final String? helperText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, _) {
        final bool obscured = controller.isObscured;
        return TextField(
          key: fieldKey,
          controller: controller,
          obscureText: false,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: null,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          decoration: InputDecoration(
            labelText: labelText,
            hintText: hintText,
            helperText: helperText,
            suffixIcon: IconButton(
              tooltip: obscured ? 'Mostrar secreto' : 'Ocultar secreto',
              onPressed: controller.toggleObscured,
              icon: Icon(
                obscured
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
              ),
            ),
          ),
        );
      },
    );
  }
}
