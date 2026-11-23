import 'package:flutter/material.dart';

/// Obsidian Studio palette tokens for AI Web & Portfolio Engine Control Plane.
abstract final class AdminColors {
  static const Color background = Color(0xFF101319);
  static const Color surface = Color(0xFF171B23);
  static const Color surfaceElevated = Color(0xFF1E242F);
  static const Color surfaceHighlight = Color(0xFF1B1C34);
  static const Color surfaceTrack = Color(0xFF232934);
  static const Color border = Color(0xFF283040);
  static const Color borderSubtle = Color(0xFF202633);
  static const Color primary = Color(0xFF635BFF);
  static const Color primarySoft = Color(0xFF847EFF);
  static const Color accent = Color(0xFF2DD4BF);
  static const Color warning = Color(0xFFF09A59);
  static const Color danger = Color(0xFFE55353);
  static const Color textPrimary = Color(0xFFF4F6FA);
  static const Color textSecondary = Color(0xFFB4BED0);
  static const Color textMuted = Color(0xFF7D8799);
}

ThemeData buildAdminTheme() {
  const ColorScheme colorScheme = ColorScheme.dark(
    primary: AdminColors.primary,
    secondary: AdminColors.accent,
    surface: AdminColors.surface,
    error: AdminColors.danger,
    onPrimary: Colors.white,
    onSecondary: Color(0xFF062320),
    onSurface: AdminColors.textPrimary,
    onError: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AdminColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF141820),
      foregroundColor: AdminColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: AdminColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AdminColors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AdminColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AdminColors.surfaceElevated,
        disabledForegroundColor: AdminColors.textMuted,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: AdminColors.surfaceElevated,
        foregroundColor: AdminColors.textPrimary,
        side: const BorderSide(color: AdminColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AdminColors.primarySoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AdminColors.surfaceElevated,
      labelStyle: const TextStyle(color: AdminColors.textMuted, fontSize: 13),
      hintStyle: const TextStyle(color: AdminColors.textMuted, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AdminColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AdminColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AdminColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: AdminColors.danger),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AdminColors.surfaceElevated,
      selectedColor: AdminColors.primary.withValues(alpha: 0.22),
      checkmarkColor: AdminColors.textPrimary,
      labelStyle: const TextStyle(color: AdminColors.textSecondary, fontSize: 12),
      secondaryLabelStyle: const TextStyle(color: AdminColors.textPrimary, fontSize: 12),
      side: const BorderSide(color: AdminColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> states) {
        if (states.contains(WidgetState.selected)) {
          return Colors.white;
        }
        return AdminColors.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> states) {
        if (states.contains(WidgetState.selected)) {
          return AdminColors.accent.withValues(alpha: 0.78);
        }
        return AdminColors.surfaceTrack;
      }),
      trackOutlineColor: WidgetStateProperty.all<Color>(AdminColors.border),
    ),
    dividerTheme: const DividerThemeData(
      color: AdminColors.borderSubtle,
      thickness: 1,
      space: 1,
    ),
    dividerColor: AdminColors.borderSubtle,
    expansionTileTheme: const ExpansionTileThemeData(
      shape: Border(),
      collapsedShape: Border(),
      tilePadding: EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      childrenPadding: EdgeInsets.fromLTRB(12, 4, 12, 12),
      iconColor: AdminColors.textSecondary,
      collapsedIconColor: AdminColors.textMuted,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AdminColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AdminColors.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFF141820),
      indicatorColor: AdminColors.primary.withValues(alpha: 0.22),
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
        (Set<WidgetState> states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? AdminColors.textPrimary
              : AdminColors.textMuted,
        ),
      ),
    ),
    dropdownMenuTheme: const DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor:
            WidgetStatePropertyAll<Color>(AdminColors.surfaceElevated),
      ),
    ),
  );
}

/// Compact outlined status/role badge inspired by clean dark SaaS dashboards.
class AdminTagChip extends StatelessWidget {
  const AdminTagChip({
    super.key,
    required this.label,
    this.color = AdminColors.primary,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
