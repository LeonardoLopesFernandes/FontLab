import 'package:flutter/material.dart';

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Brightness brightness;
  final Color backgroundTop;
  final Color backgroundBottom;
  final Color glowPrimary;
  final Color glowSecondary;
  final Color surface;
  final Color surfaceStrong;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color accentSecondary;
  final Color onAccent;
  final Color success;
  final Color warning;
  final Color danger;

  const AppPalette({
    required this.brightness,
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.glowPrimary,
    required this.glowSecondary,
    required this.surface,
    required this.surfaceStrong,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.accentSecondary,
    required this.onAccent,
    required this.success,
    required this.warning,
    required this.danger,
  });

  bool get isDark => brightness == Brightness.dark;

  static const AppPalette light = AppPalette(
    brightness: Brightness.light,
    backgroundTop: Color(0xFFF4F6FC),
    backgroundBottom: Color(0xFFE6ECF8),
    glowPrimary: Color(0x385B6CFF),
    glowSecondary: Color(0x2A22C3A6),
    surface: Color(0xD9FFFFFF),
    surfaceStrong: Color(0xFFFFFFFF),
    border: Color(0x14000000),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textTertiary: Color(0xFF94A3B8),
    accent: Color(0xFF5B6CFF),
    accentSecondary: Color(0xFF1FC2A8),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF16A34A),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
  );

  static const AppPalette dark = AppPalette(
    brightness: Brightness.dark,
    backgroundTop: Color(0xFF070B14),
    backgroundBottom: Color(0xFF0E1729),
    glowPrimary: Color(0x475B6CFF),
    glowSecondary: Color(0x3322C3A6),
    surface: Color(0x14FFFFFF),
    surfaceStrong: Color(0x1FFFFFFF),
    border: Color(0x1FFFFFFF),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFFB7C3D9),
    textTertiary: Color(0xFF7C8AA5),
    accent: Color(0xFF7C8CFF),
    accentSecondary: Color(0xFF3DDCC0),
    onAccent: Color(0xFF0B1220),
    success: Color(0xFF34D399),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
  );

  @override
  AppPalette copyWith({
    Brightness? brightness,
    Color? backgroundTop,
    Color? backgroundBottom,
    Color? glowPrimary,
    Color? glowSecondary,
    Color? surface,
    Color? surfaceStrong,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? accentSecondary,
    Color? onAccent,
    Color? success,
    Color? warning,
    Color? danger,
  }) {
    return AppPalette(
      brightness: brightness ?? this.brightness,
      backgroundTop: backgroundTop ?? this.backgroundTop,
      backgroundBottom: backgroundBottom ?? this.backgroundBottom,
      glowPrimary: glowPrimary ?? this.glowPrimary,
      glowSecondary: glowSecondary ?? this.glowSecondary,
      surface: surface ?? this.surface,
      surfaceStrong: surfaceStrong ?? this.surfaceStrong,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      onAccent: onAccent ?? this.onAccent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return t < 0.5 ? this : other;
  }
}

extension PaletteContext on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}
