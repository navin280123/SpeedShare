import 'package:flutter/material.dart';

/// Design tokens matching the SpeedShare redesign specification for both light and dark modes.
@immutable
class SpeedShareColors extends ThemeExtension<SpeedShareColors> {
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color ink;
  final Color muted;
  final Color line;
  final Color accent;
  final Color accentSoft;
  final Color onAccent;
  final Color ok;
  final Color okSoft;
  final Color error;
  final Color errorSoft;

  const SpeedShareColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.ok,
    required this.okSoft,
    required this.error,
    required this.errorSoft,
  });

  static const SpeedShareColors light = SpeedShareColors(
    bg: Color(0xFFEEF2F6),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE3E9F0),
    ink: Color(0xFF0E1726),
    muted: Color(0xFF566478),
    line: Color(0xFFD5DDE7),
    accent: Color(0xFF2540E8),
    accentSoft: Color(0xFFE1E7FF),
    onAccent: Color(0xFFFFFFFF),
    ok: Color(0xFF0E7F5A),
    okSoft: Color(0xFFDCF2E8),
    error: Color(0xFFC62828),
    errorSoft: Color(0xFFFDE8E8),
  );

  static const SpeedShareColors dark = SpeedShareColors(
    bg: Color(0xFF0D131B),
    surface: Color(0xFF151D28),
    surface2: Color(0xFF1E2835),
    ink: Color(0xFFE8EDF4),
    muted: Color(0xFF93A1B5),
    line: Color(0xFF263140),
    accent: Color(0xFF7F94FF),
    accentSoft: Color(0xFF1D2646),
    onAccent: Color(0xFF0A0F1E),
    ok: Color(0xFF4CD39B),
    okSoft: Color(0xFF12332A),
    error: Color(0xFFFF8A80),
    errorSoft: Color(0xFF331B1E),
  );

  @override
  SpeedShareColors copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? ink,
    Color? muted,
    Color? line,
    Color? accent,
    Color? accentSoft,
    Color? onAccent,
    Color? ok,
    Color? okSoft,
    Color? error,
    Color? errorSoft,
  }) {
    return SpeedShareColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      line: line ?? this.line,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      ok: ok ?? this.ok,
      okSoft: okSoft ?? this.okSoft,
      error: error ?? this.error,
      errorSoft: errorSoft ?? this.errorSoft,
    );
  }

  @override
  SpeedShareColors lerp(ThemeExtension<SpeedShareColors>? other, double t) {
    if (other is! SpeedShareColors) return this;
    return SpeedShareColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      line: Color.lerp(line, other.line, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      ok: Color.lerp(ok, other.ok, t)!,
      okSoft: Color.lerp(okSoft, other.okSoft, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorSoft: Color.lerp(errorSoft, other.errorSoft, t)!,
    );
  }
}

/// Shorthand accessor for [SpeedShareColors] from a [BuildContext].
extension SpeedShareThemeContext on BuildContext {
  SpeedShareColors get ss {
    final ext = Theme.of(this).extension<SpeedShareColors>();
    if (ext != null) return ext;
    return Theme.of(this).brightness == Brightness.dark
        ? SpeedShareColors.dark
        : SpeedShareColors.light;
  }
}

/// Provides light and dark [ThemeData] matching the SpeedShare redesign.
class SpeedShareTheme {
  SpeedShareTheme._();

  static ThemeData light() => _build(Brightness.light, SpeedShareColors.light);
  static ThemeData dark() => _build(Brightness.dark, SpeedShareColors.dark);

  static ThemeData _build(Brightness brightness, SpeedShareColors c) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.onAccent,
      primaryContainer: c.accentSoft,
      onPrimaryContainer: c.accent,
      secondary: c.ok,
      onSecondary: c.onAccent,
      secondaryContainer: c.okSoft,
      onSecondaryContainer: c.ok,
      error: c.error,
      onError: c.onAccent,
      surface: c.surface,
      onSurface: c.ink,
      onSurfaceVariant: c.muted,
      outline: c.line,
      outlineVariant: c.line,
      surfaceContainerHighest: c.surface2,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.bg,
      cardColor: c.surface,
      dividerColor: c.line,
      focusColor: c.accent.withValues(alpha: 0.22),
      hoverColor: c.surface2.withValues(alpha: 0.7),
      highlightColor: c.accentSoft.withValues(alpha: 0.5),
      splashFactory: InkSparkle.splashFactory,
      extensions: [c],
      textTheme: TextTheme(
        headlineLarge: TextStyle(
          fontSize: 28,
          height: 1.1,
          letterSpacing: -0.8,
          fontWeight: FontWeight.w600,
          color: c.ink,
        ),
        headlineSmall: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: c.ink,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: c.ink,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.45,
          color: c.ink,
        ),
        bodySmall: TextStyle(
          fontSize: 13,
          height: 1.4,
          color: c.muted,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: c.surface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.line, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          color: c.ink,
        ),
        iconTheme: IconThemeData(color: c.ink),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          elevation: 0,
          foregroundColor: c.ink,
          backgroundColor: c.surface2,
          side: BorderSide(color: c.line, width: 1),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.line, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: c.line,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.bg,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        hintStyle: TextStyle(color: c.muted, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: c.accent, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? const Color(0xFFE8EDF4) : const Color(0xFF0E1726),
        contentTextStyle: TextStyle(
          color: isDark ? const Color(0xFF0D131B) : const Color(0xFFEEF2F6),
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: c.surface,
        selectedItemColor: c.accent,
        unselectedItemColor: c.muted,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }
}
