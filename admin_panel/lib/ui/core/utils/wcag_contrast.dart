import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../data/models/openapi_models.dart';

/// Parses a `#RRGGBB` hex string into a Flutter [Color], or returns `null`.
Color? parseHexColor(String raw) {
  final String cleaned = raw.trim();
  if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(cleaned)) {
    return null;
  }
  final int rgb = int.parse(cleaned.substring(1), radix: 16);
  return Color(0xFF000000 | rgb);
}

double _linearizeChannel(double channel) {
  if (channel <= 0.04045) {
    return channel / 12.92;
  }
  return math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

/// Computes W3C WCAG 2.1 relative luminance in `[0.0, 1.0]`.
double wcagRelativeLuminance(Color color) {
  final double r = _linearizeChannel(color.r);
  final double g = _linearizeChannel(color.g);
  final double b = _linearizeChannel(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

/// Returns true if a `#RRGGBB` hex color has W3C relative luminance >= 0.5.
bool isLightHexColor(String raw) {
  final Color parsed = parseHexColor(raw) ?? const Color(0xFF0B0F19);
  return wcagRelativeLuminance(parsed) >= 0.5;
}

/// Computes WCAG 2.1 contrast ratio in `[1.0, 21.0]`.
double wcagContrastRatio(Color a, Color b) {
  final double lumA = wcagRelativeLuminance(a);
  final double lumB = wcagRelativeLuminance(b);
  final double lighter = math.max(lumA, lumB);
  final double darker = math.min(lumA, lumB);
  final double ratio = (lighter + 0.05) / (darker + 0.05);
  return (ratio * 100).roundToDouble() / 100.0;
}

/// Evaluates WCAG AA contrast ratios across critical UI color pairs.
Map<String, double> evaluateStyleContrast({
  required String backgroundColor,
  required String surfaceColor,
  required String textColor,
  required String mutedTextColor,
  required String activeBgColor,
  required String activeTextColor,
}) {
  final Color bg = parseHexColor(backgroundColor) ?? const Color(0xFF0B0F19);
  final Color surface = parseHexColor(surfaceColor) ?? const Color(0xFF111827);
  final Color text = parseHexColor(textColor) ?? const Color(0xFFF8FAFC);
  final Color muted = parseHexColor(mutedTextColor) ?? const Color(0xFF94A3B8);
  final Color activeBg = parseHexColor(activeBgColor) ?? const Color(0xFF2563EB);
  final Color activeText = parseHexColor(activeTextColor) ?? Colors.white;

  return <String, double>{
    'text_on_background': wcagContrastRatio(text, bg),
    'text_on_surface': wcagContrastRatio(text, surface),
    'active_text_on_active_bg': wcagContrastRatio(activeText, activeBg),
    'muted_on_background': wcagContrastRatio(muted, bg),
    'muted_on_surface': wcagContrastRatio(muted, surface),
  };
}

/// Returns human-readable WCAG AA violation messages for a palette.
List<String> wcagViolationsForColors({
  required String backgroundColor,
  required String surfaceColor,
  required String textColor,
  required String mutedTextColor,
  required String activeBgColor,
  required String activeTextColor,
}) {
  final Map<String, double> ratios = evaluateStyleContrast(
    backgroundColor: backgroundColor,
    surfaceColor: surfaceColor,
    textColor: textColor,
    mutedTextColor: mutedTextColor,
    activeBgColor: activeBgColor,
    activeTextColor: activeTextColor,
  );
  final List<String> violations = <String>[];
  if ((ratios['text_on_background'] ?? 0) < 4.5) {
    violations.add(
      'Texto / Fondo: ${ratios['text_on_background']?.toStringAsFixed(2)}:1 (mínimo 4.5:1)',
    );
  }
  if ((ratios['text_on_surface'] ?? 0) < 4.5) {
    violations.add(
      'Texto / Tarjeta: ${ratios['text_on_surface']?.toStringAsFixed(2)}:1 (mínimo 4.5:1)',
    );
  }
  if ((ratios['active_text_on_active_bg'] ?? 0) < 4.5) {
    violations.add(
      'Botón Activo: ${ratios['active_text_on_active_bg']?.toStringAsFixed(2)}:1 (mínimo 4.5:1)',
    );
  }
  if ((ratios['muted_on_background'] ?? 0) < 3.0) {
    violations.add(
      'Texto secundario / Fondo: ${ratios['muted_on_background']?.toStringAsFixed(2)}:1 (mínimo 3.0:1)',
    );
  }
  if ((ratios['muted_on_surface'] ?? 0) < 3.0) {
    violations.add(
      'Texto secundario / Tarjeta: ${ratios['muted_on_surface']?.toStringAsFixed(2)}:1 (mínimo 3.0:1)',
    );
  }
  return violations;
}

/// Evaluates WCAG AA contrast violations for a [CustomStyleTheme].
List<String> wcagViolationsForStyle(CustomStyleTheme style) {
  return wcagViolationsForColors(
    backgroundColor: style.backgroundColor,
    surfaceColor: style.surfaceColor,
    textColor: style.textColor,
    mutedTextColor: style.mutedTextColor,
    activeBgColor: style.activeBgColor,
    activeTextColor: style.activeTextColor,
  );
}

/// Automatically adjusts foreground text, muted text, and active text colors to meet WCAG AA contrast.
({String textColor, String mutedTextColor, String activeTextColor})
    autoFixPaletteForWcagAa({
  required String backgroundColor,
  required String surfaceColor,
  required String activeBgColor,
  required String textColor,
  required String mutedTextColor,
  required String activeTextColor,
}) {
  final Color bg = parseHexColor(backgroundColor) ?? const Color(0xFF0B0F19);
  final Color surface = parseHexColor(surfaceColor) ?? const Color(0xFF111827);
  final Color activeBg = parseHexColor(activeBgColor) ?? const Color(0xFF2563EB);
  final bool lightSurface =
      (wcagRelativeLuminance(bg) + wcagRelativeLuminance(surface)) / 2 >= 0.45;

  String nextText = textColor;
  final Color parsedText = parseHexColor(textColor) ?? const Color(0xFFF8FAFC);
  if (wcagContrastRatio(parsedText, bg) < 4.5 ||
      wcagContrastRatio(parsedText, surface) < 4.5) {
    nextText = lightSurface ? '#0F172A' : '#F8FAFC';
  }

  String nextMuted = mutedTextColor;
  final Color parsedMuted =
      parseHexColor(mutedTextColor) ?? const Color(0xFF94A3B8);
  if (wcagContrastRatio(parsedMuted, bg) < 3.0 ||
      wcagContrastRatio(parsedMuted, surface) < 3.0) {
    nextMuted = lightSurface ? '#475569' : '#CBD5E1';
  }

  String nextActiveText = activeTextColor;
  final Color parsedActiveText = parseHexColor(activeTextColor) ?? Colors.white;
  if (wcagContrastRatio(parsedActiveText, activeBg) < 4.5) {
    final Color white = const Color(0xFFFFFFFF);
    final Color dark = const Color(0xFF09090B);
    nextActiveText =
        wcagContrastRatio(white, activeBg) >= wcagContrastRatio(dark, activeBg)
            ? '#FFFFFF'
            : '#09090B';
  }

  return (
    textColor: nextText,
    mutedTextColor: nextMuted,
    activeTextColor: nextActiveText,
  );
}
