import 'package:flutter/material.dart';

import '../theme/admin_theme.dart';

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
              Icon(
                Icons.edit_note_outlined,
                color: AdminColors.of(dialogContext).primarySoft,
              ),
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
    final AdminPalette colors = AdminColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                widget.labelText,
                style: TextStyle(
                  color: colors.textSecondary,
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
          dropdownColor: AdminColors.of(context).surfaceElevated,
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
    this.color,
    this.icon = Icons.info_outline,
    this.trailing,
    this.onDismiss,
  });

  final String message;
  final Color? color;
  final IconData icon;
  final Widget? trailing;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final AdminPalette colors = AdminColors.of(context);
    final Color effectiveColor = color ?? colors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: colors.isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(colors.cardRadius),
        border: Border.all(
          color: effectiveColor.withValues(alpha: colors.isDark ? 0.45 : 0.36),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Icon(icon, color: effectiveColor, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: effectiveColor,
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
              icon: Icon(Icons.close, size: 16, color: effectiveColor),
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
    final AdminPalette colors = AdminColors.of(context);
    final (Color color, IconData icon) = switch (feedback.severity) {
      FeedbackSeverity.success => (colors.accent, Icons.check_circle_outline),
      FeedbackSeverity.warning => (colors.warning, Icons.warning_amber_rounded),
      FeedbackSeverity.error => (colors.danger, Icons.error_outline),
      FeedbackSeverity.info => (colors.primarySoft, Icons.info_outline),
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

/// Dual-theme studio backdrop with subtle geometric vector watermark.
class AdminStudioBackdrop extends StatelessWidget {
  const AdminStudioBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AdminPalette colors = AdminColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.background),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _StudioWatermarkPainter(
                    strokeColor: colors.textPrimary.withValues(
                      alpha: colors.isDark ? 0.025 : 0.032,
                    ),
                    accentColor: colors.border.withValues(
                      alpha: colors.isDark ? 0.25 : 0.45,
                    ),
                  ),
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
  const _StudioWatermarkPainter({
    required this.strokeColor,
    required this.accentColor,
  });

  final Color strokeColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width * 0.56;
    final double cy = size.height * 0.52;
    final double radius = (size.shortestSide * 0.42).clamp(180.0, 420.0);

    final Paint strokePaint = Paint()
      ..color = strokeColor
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
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(Offset(cx, cy), radius * 1.04, accentPaint);
  }

  @override
  bool shouldRepaint(covariant _StudioWatermarkPainter oldDelegate) =>
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.accentColor != accentColor;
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
    final AdminPalette colors = AdminColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(colors.controlRadius),
            color: colors.primary,
            border: Border.all(
              color: colors.border,
            ),
          ),
          child: Icon(
            Icons.hexagon_outlined,
            size: 18,
            color: colors.onPrimary,
          ),
        ),
        if (!compact) ...<Widget>[
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'AI Web Studio',
                style: TextStyle(
                  color: colors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                ),
              ),
              Text(
                'Control Plane · \$0/mes',
                style: TextStyle(
                  color: colors.textMuted,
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
    final AdminPalette colors = AdminColors.of(context);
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
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                        letterSpacing: -0.4,
                      ),
                    ),
                    ...badges,
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: colors.textMuted,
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

/// Structured card with clean header, optional counter, and hairline divider.
class AdminSectionCard extends StatelessWidget {
  const AdminSectionCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.countBadge,
    this.headerTrailing,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final String? countBadge;
  final Widget? headerTrailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final AdminPalette colors = AdminColors.of(context);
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
                        Icon(
                          icon,
                          color: iconColor ?? colors.primarySoft,
                          size: 19,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                            letterSpacing: -0.15,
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
                            color: colors.surfaceTrack,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: colors.border),
                          ),
                          child: Text(
                            countBadge!,
                            style: TextStyle(
                              color: colors.textSecondary,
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
                style: TextStyle(color: colors.textMuted, fontSize: 12.5),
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

/// Framed highlight container adapting cleanly to Vercel Stark & Swiss Paper.
class AdminAccentFrame extends StatelessWidget {
  const AdminAccentFrame({
    super.key,
    required this.child,
    this.borderColor,
    this.backgroundColor,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final Color? borderColor;
  final Color? backgroundColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final AdminPalette colors = AdminColors.of(context);
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? colors.surfaceHighlight,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        border: Border.all(
          color: borderColor ?? colors.navActiveBorder,
          width: 1.15,
        ),
      ),
      child: child,
    );
  }
}

/// Segmented pill switch (e.g., "Todos | Activos | Mantenimiento").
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
    final AdminPalette colors = AdminColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceTrack,
        borderRadius: BorderRadius.circular(colors.cardRadius),
        border: Border.all(color: colors.border),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: options.map((({T value, String label, Key? key}) opt) {
          final bool active = opt.value == selected;
          return Material(
            key: opt.key,
            color: active ? colors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(colors.controlRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(colors.controlRadius),
              onTap: () => onChanged(opt.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Text(
                  opt.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? colors.textPrimary : colors.textMuted,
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
    final AdminPalette colors = AdminColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: onPressed == null
            ? colors.surfaceElevated
            : colors.danger,
        borderRadius: BorderRadius.circular(colors.controlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(colors.controlRadius),
          onTap: onPressed,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              icon,
              size: 16,
              color: onPressed == null ? colors.textMuted : Colors.white,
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
