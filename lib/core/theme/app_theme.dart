import 'package:flutter/material.dart';

/// Apple 风格主题：极简、浅色默认、柔和圆角、轻阴影。
///
/// 颜色、字体、圆角、阴影、间距统一在此管理。
class AppTheme {
  AppTheme._();

  static const double radiusCard = 16;
  static const double radiusButton = 12;
  static const double paddingPage = 20;

  static const Color _lightBackground = Color(0xFFF2F2F7);
  static const Color _lightSurface = Colors.white;
  static const Color _lightText = Color(0xFF1C1C1E);
  static const Color _lightSecondaryText = Color(0xFF8E8E93);
  static const Color _accent = Color(0xFF007AFF);

  static const Color _darkBackground = Color(0xFF000000);
  static const Color _darkSurface = Color(0xFF1C1C1E);
  static const Color _darkText = Color(0xFFF2F2F7);
  static const Color _darkSecondaryText = Color(0xFF8E8E93);

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: _lightBackground,
      colorScheme: const ColorScheme.light(
        primary: _accent,
        surface: _lightSurface,
        onSurface: _lightText,
      ),
      textTheme: const TextTheme(
        titleLarge: TextStyle(
            fontSize: 28, fontWeight: FontWeight.w700, color: _lightText),
        titleMedium: TextStyle(
            fontSize: 20, fontWeight: FontWeight.w600, color: _lightText),
        bodyLarge: TextStyle(fontSize: 16, color: _lightText),
        bodyMedium: TextStyle(fontSize: 14, color: _lightText),
        bodySmall: TextStyle(fontSize: 12, color: _lightSecondaryText),
      ),
      cardTheme: CardTheme(
        color: _lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: _lightBackground,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontSize: 28, fontWeight: FontWeight.w700, color: _lightText),
      ),
    );
  }

  static ThemeData get dark {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _darkBackground,
      colorScheme: const ColorScheme.dark(
        primary: _accent,
        surface: _darkSurface,
        onSurface: _darkText,
      ),
      textTheme: const TextTheme(
        titleLarge: TextStyle(
            fontSize: 28, fontWeight: FontWeight.w700, color: _darkText),
        titleMedium: TextStyle(
            fontSize: 20, fontWeight: FontWeight.w600, color: _darkText),
        bodyLarge: TextStyle(fontSize: 16, color: _darkText),
        bodyMedium: TextStyle(fontSize: 14, color: _darkText),
        bodySmall: TextStyle(fontSize: 12, color: _darkSecondaryText),
      ),
      cardTheme: CardTheme(
        color: _darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: _darkBackground,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
            fontSize: 28, fontWeight: FontWeight.w700, color: _darkText),
      ),
    );
  }
}
