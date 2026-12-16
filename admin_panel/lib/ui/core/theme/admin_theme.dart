import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../utils/theme_mode_storage.dart';

/// Semantic design tokens for the AI Web & Portfolio Engine Control Plane.
///
/// Supports two coordinated professional themes in Balanced density:
/// - **Vercel Stark** (`Brightness.dark`): stark monochrome obsidian with surgical cyan accent.
/// - **Swiss Paper** (`Brightness.light`): warm editorial paper with charcoal ink and deep teal accent.
@immutable
class AdminPalette extends ThemeExtension<AdminPalette> {
  const AdminPalette({
    required this.brightness,
    required this.background,
    required this.chrome,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceHighlight,
    required this.surfaceTrack,
    required this.border,
    required this.borderSubtle,
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.accent,
    required this.onAccent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.navActiveBg,
    required this.navActiveBorder,
    required this.cardRadius,
    required this.controlRadius,
    required this.cardShadowColor,
  });

  final Brightness brightness;
  final Color background;
  final Color chrome;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceHighlight;
  final Color surfaceTrack;
  final Color border;
  final Color borderSubtle;
  final Color primary;
  final Color onPrimary;
  final Color primarySoft;
  final Color accent;
  final Color onAccent;
  final Color success;
  final Color warning;
  final Color danger;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color navActiveBg;
  final Color navActiveBorder;
  final double cardRadius;
  final double controlRadius;
  final Color cardShadowColor;

  bool get isDark => brightness == Brightness.dark;

  /// Vercel Stark (Dark) — High-contrast monochrome engineering console.
  static const AdminPalette vercelDark = AdminPalette(
    brightness: Brightness.dark,
    background: Color(0xFF000000),
    chrome: Color(0xFF050505),
    surface: Color(0xFF0A0A0A),
    surfaceElevated: Color(0xFF141414),
    surfaceHighlight: Color(0xFF171717),
    surfaceTrack: Color(0xFF1A1A1A),
    border: Color(0xFF262626),
    borderSubtle: Color(0xFF1C1C1C),
    primary: Color(0xFFFAFAFA),
    onPrimary: Color(0xFF09090B),
    primarySoft: Color(0xFFE5E5E5),
    accent: Color(0xFF38BDF8),
    onAccent: Color(0xFF041E2B),
    success: Color(0xFF22C55E),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    textPrimary: Color(0xFFFAFAFA),
    textSecondary: Color(0xFFA3A3A3),
    textMuted: Color(0xFF737373),
    navActiveBg: Color(0xFF171717),
    navActiveBorder: Color(0xFF3F3F46),
    cardRadius: 8,
    controlRadius: 6,
    cardShadowColor: Colors.transparent,
  );

  /// Swiss Paper (Light) — Warm editorial stone surface with charcoal ink.
  static const AdminPalette swissLight = AdminPalette(
    brightness: Brightness.light,
    background: Color(0xFFFAF9F6),
    chrome: Color(0xFFF3F1EC),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF5F3EE),
    surfaceHighlight: Color(0xFFEFECE4),
    surfaceTrack: Color(0xFFEBE7DD),
    border: Color(0xFFE4E0D6),
    borderSubtle: Color(0xFFECE8DF),
    primary: Color(0xFF1C1917),
    onPrimary: Color(0xFFFAF9F6),
    primarySoft: Color(0xFF44403C),
    accent: Color(0xFF0F766E),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFB91C1C),
    textPrimary: Color(0xFF1C1917),
    textSecondary: Color(0xFF57534E),
    textMuted: Color(0xFF78716C),
    navActiveBg: Color(0xFFFFFFFF),
    navActiveBorder: Color(0xFFD6D1C5),
    cardRadius: 10,
    controlRadius: 7,
    cardShadowColor: Color(0x121C1917),
  );

  @override
  AdminPalette copyWith({
    Brightness? brightness,
    Color? background,
    Color? chrome,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceHighlight,
    Color? surfaceTrack,
    Color? border,
    Color? borderSubtle,
    Color? primary,
    Color? onPrimary,
    Color? primarySoft,
    Color? accent,
    Color? onAccent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? navActiveBg,
    Color? navActiveBorder,
    double? cardRadius,
    double? controlRadius,
    Color? cardShadowColor,
  }) {
    return AdminPalette(
      brightness: brightness ?? this.brightness,
      background: background ?? this.background,
      chrome: chrome ?? this.chrome,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceHighlight: surfaceHighlight ?? this.surfaceHighlight,
      surfaceTrack: surfaceTrack ?? this.surfaceTrack,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      primarySoft: primarySoft ?? this.primarySoft,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      navActiveBg: navActiveBg ?? this.navActiveBg,
      navActiveBorder: navActiveBorder ?? this.navActiveBorder,
      cardRadius: cardRadius ?? this.cardRadius,
      controlRadius: controlRadius ?? this.controlRadius,
      cardShadowColor: cardShadowColor ?? this.cardShadowColor,
    );
  }

  @override
  AdminPalette lerp(covariant ThemeExtension<AdminPalette>? other, double t) {
    if (other is! AdminPalette) {
      return this;
    }
    return AdminPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: Color.lerp(background, other.background, t) ?? background,
      chrome: Color.lerp(chrome, other.chrome, t) ?? chrome,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceElevated:
          Color.lerp(surfaceElevated, other.surfaceElevated, t) ??
              surfaceElevated,
      surfaceHighlight:
          Color.lerp(surfaceHighlight, other.surfaceHighlight, t) ??
              surfaceHighlight,
      surfaceTrack:
          Color.lerp(surfaceTrack, other.surfaceTrack, t) ?? surfaceTrack,
      border: Color.lerp(border, other.border, t) ?? border,
      borderSubtle:
          Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t) ?? onPrimary,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t) ?? primarySoft,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      onAccent: Color.lerp(onAccent, other.onAccent, t) ?? onAccent,
      success: Color.lerp(success, other.success, t) ?? success,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      navActiveBg: Color.lerp(navActiveBg, other.navActiveBg, t) ?? navActiveBg,
      navActiveBorder:
          Color.lerp(navActiveBorder, other.navActiveBorder, t) ??
              navActiveBorder,
      cardRadius: lerpDouble(cardRadius, other.cardRadius, t) ?? cardRadius,
      controlRadius:
          lerpDouble(controlRadius, other.controlRadius, t) ?? controlRadius,
      cardShadowColor:
          Color.lerp(cardShadowColor, other.cardShadowColor, t) ??
              cardShadowColor,
    );
  }
}

/// Manages `ThemeMode` (defaults to `ThemeMode.system`) with browser persistence.
class AdminThemeController extends ChangeNotifier {
  AdminThemeController({ThemeMode? initialMode})
      : _themeMode = initialMode ?? _parseStored(readStoredAdminThemeMode());

  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  static ThemeMode _parseStored(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) {
      return;
    }
    _themeMode = mode;
    writeStoredAdminThemeMode(mode.name);
    notifyListeners();
  }

  /// Toggles immediately to the opposite of the currently rendered brightness.
  void toggleBrightness(Brightness currentBrightness) {
    setThemeMode(
      currentBrightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark,
    );
  }
}

/// Accessor helper for theme-aware palette tokens and dark-mode fallback constants.
abstract final class AdminColors {
  static AdminPalette of(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<AdminPalette>() ??
        (theme.brightness == Brightness.light
            ? AdminPalette.swissLight
            : AdminPalette.vercelDark);
  }

  // Fallback constants aligned with Vercel Stark (dark) for non-context code.
  static const Color background = Color(0xFF000000);
  static const Color chrome = Color(0xFF050505);
  static const Color surface = Color(0xFF0A0A0A);
  static const Color surfaceElevated = Color(0xFF141414);
  static const Color surfaceHighlight = Color(0xFF171717);
  static const Color surfaceTrack = Color(0xFF1A1A1A);
  static const Color border = Color(0xFF262626);
  static const Color borderSubtle = Color(0xFF1C1C1C);
  static const Color primary = Color(0xFFFAFAFA);
  static const Color primarySoft = Color(0xFFE5E5E5);
  static const Color accent = Color(0xFF38BDF8);
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFFBBF24);
  static const Color danger = Color(0xFFF87171);
  static const Color textPrimary = Color(0xFFFAFAFA);
  static const Color textSecondary = Color(0xFFA3A3A3);
  static const Color textMuted = Color(0xFF737373);
}

extension AdminPaletteBuildContext on BuildContext {
  AdminPalette get adminColors => AdminColors.of(this);
}

ThemeData buildAdminDarkTheme() => _buildThemeFromPalette(AdminPalette.vercelDark);

ThemeData buildAdminLightTheme() => _buildThemeFromPalette(AdminPalette.swissLight);

/// Default dark theme builder (kept for backwards compatibility).
ThemeData buildAdminTheme() => buildAdminDarkTheme();

ThemeData _buildThemeFromPalette(AdminPalette p) {
  final ColorScheme colorScheme = ColorScheme(
    brightness: p.brightness,
    primary: p.primary,
    onPrimary: p.onPrimary,
    secondary: p.accent,
    onSecondary: p.onAccent,
    error: p.danger,
    onError: p.isDark ? const Color(0xFF180404) : Colors.white,
    surface: p.surface,
    onSurface: p.textPrimary,
    outline: p.border,
    outlineVariant: p.borderSubtle,
  );

  final BorderRadius cardRadius = BorderRadius.circular(p.cardRadius);
  final BorderRadius ctrlRadius = BorderRadius.circular(p.controlRadius);

  return ThemeData(
    useMaterial3: true,
    brightness: p.brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: p.background,
    extensions: <ThemeExtension<dynamic>>[p],
    textTheme: (p.isDark
            ? Typography.material2021().white
            : Typography.material2021().black)
        .apply(
      bodyColor: p.textPrimary,
      displayColor: p.textPrimary,
    ),
    iconTheme: IconThemeData(color: p.textSecondary, size: 19),
    appBarTheme: AppBarTheme(
      backgroundColor: p.chrome,
      foregroundColor: p.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      iconTheme: IconThemeData(color: p.textSecondary),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: p.isDark ? 0 : 1,
      shadowColor: p.cardShadowColor,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: cardRadius,
        side: BorderSide(color: p.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: p.primary,
        foregroundColor: p.onPrimary,
        disabledBackgroundColor: p.surfaceElevated,
        disabledForegroundColor: p.textMuted,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: ctrlRadius),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 13,
          letterSpacing: -0.1,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: p.surfaceElevated,
        foregroundColor: p.textPrimary,
        disabledForegroundColor: p.textMuted,
        side: BorderSide(color: p.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: ctrlRadius),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.primarySoft,
        shape: RoundedRectangleBorder(borderRadius: ctrlRadius),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surfaceElevated,
      labelStyle: TextStyle(color: p.textMuted, fontSize: 13),
      hintStyle: TextStyle(color: p.textMuted, fontSize: 13),
      helperStyle: TextStyle(color: p.textMuted, fontSize: 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: ctrlRadius,
        borderSide: BorderSide(color: p.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: ctrlRadius,
        borderSide: BorderSide(color: p.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: ctrlRadius,
        borderSide: BorderSide(color: p.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: ctrlRadius,
        borderSide: BorderSide(color: p.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: ctrlRadius,
        borderSide: BorderSide(color: p.danger, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.surfaceElevated,
      selectedColor: p.isDark
          ? p.primary.withValues(alpha: 0.16)
          : p.primary.withValues(alpha: 0.12),
      checkmarkColor: p.textPrimary,
      labelStyle: TextStyle(color: p.textSecondary, fontSize: 12),
      secondaryLabelStyle: TextStyle(
        color: p.textPrimary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(color: p.border),
      shape: RoundedRectangleBorder(borderRadius: ctrlRadius),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color>(
        (Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) {
            return p.onAccent;
          }
          return p.textMuted;
        },
      ),
      trackColor: WidgetStateProperty.resolveWith<Color>(
        (Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) {
            return p.accent;
          }
          return p.surfaceTrack;
        },
      ),
      trackOutlineColor: WidgetStateProperty.all<Color>(p.border),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith<Color?>((Set<WidgetState> s) {
        if (s.contains(WidgetState.selected)) {
          return p.primary;
        }
        return null;
      }),
      checkColor: WidgetStateProperty.all<Color>(p.onPrimary),
      side: BorderSide(color: p.border, width: 1.4),
    ),
    dividerTheme: DividerThemeData(
      color: p.borderSubtle,
      thickness: 1,
      space: 1,
    ),
    dividerColor: p.borderSubtle,
    expansionTileTheme: ExpansionTileThemeData(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      childrenPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      iconColor: p.textSecondary,
      collapsedIconColor: p.textMuted,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: cardRadius,
        side: BorderSide(color: p.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.isDark ? p.surfaceElevated : p.primary,
      contentTextStyle: TextStyle(
        color: p.isDark ? p.textPrimary : p.onPrimary,
        fontSize: 13,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: ctrlRadius,
        side: BorderSide(color: p.border),
      ),
      behavior: SnackBarBehavior.floating,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.chrome,
      indicatorColor: p.navActiveBg,
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
        (Set<WidgetState> states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? p.textPrimary
              : p.textMuted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
        (Set<WidgetState> states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? p.textPrimary
              : p.textMuted,
        ),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(p.surfaceElevated),
        surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: ctrlRadius,
        side: BorderSide(color: p.border),
      ),
    ),
  );
}

/// Compact outlined status/role badge adapting cleanly to Vercel Stark & Swiss Paper.
class AdminTagChip extends StatelessWidget {
  const AdminTagChip({
    super.key,
    required this.label,
    this.color,
    this.icon,
  });

  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final AdminPalette p = AdminColors.of(context);
    final Color effectiveColor = color ?? p.primarySoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: effectiveColor.withValues(alpha: p.isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(p.controlRadius),
        border: Border.all(
          color: effectiveColor.withValues(alpha: p.isDark ? 0.48 : 0.36),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13, color: effectiveColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: effectiveColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
