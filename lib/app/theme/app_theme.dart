import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const _lightScheme = ColorScheme.light(
    primary: Color(0xFF2563EB),
    onPrimary: Colors.white,
    secondary: Color(0xFF2563EB),
    surface: Color(0xFFF6F7F9),
    error: Color(0xFFDC2626),
  );
  static const _darkScheme = ColorScheme.dark(
    primary: Color(0xFF3B82F6),
    onPrimary: Colors.white,
    secondary: Color(0xFF3B82F6),
    surface: Color(0xFF1C1E22),
    error: Color(0xFFF87171),
  );

  static ThemeData light() => _theme(_lightScheme, const Color(0xFFFFFFFF));
  static ThemeData dark() => _theme(_darkScheme, const Color(0xFF121316));

  static ThemeData _theme(ColorScheme scheme, Color background) => ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: background,
        appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: scheme.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
        ),
      );
}
