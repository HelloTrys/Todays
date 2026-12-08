import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Apple 风格主题：极简、浅色默认、柔和圆角、轻阴影。
///
/// 颜色、字体、圆角、阴影、间距统一在此管理。
///
/// 对齐基线（全 App 统一）：
/// - 页面横向边距一律 [paddingPage]（20）；
/// - 卡片内边距一律 [paddingCard]（16），卡片自身 margin 为 0，
///   卡片外缘与正文左缘对齐；
/// - ListTile 内容边距为 0，标题左缘与正文左缘对齐。
class AppTheme {
  AppTheme._();

  static const double radiusCard = 16;
  static const double radiusButton = 12;
  static const double paddingPage = 20;
  static const double paddingCard = 16;

  /// 状态栏 overlay：全程透明，图标亮度按主题适配。
  ///
  /// 浅色主题用深色图标（statusBarBrightness light 表示状态栏底色浅），
  /// 深色主题用浅色图标。底部手势条同样透明，避免出现色带。
  static const SystemUiOverlayStyle lightOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  static const SystemUiOverlayStyle darkOverlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  /// 带 AppBar 的页面内容上边距：状态栏高度 + 工具栏高度 + 8。
  ///
  /// 配合透明 AppBar + extendBodyBehindAppBar 使用：内容从状态栏
  /// 区域下方开始，背景可延伸到状态栏之下。
  static double topInsetWithAppBar(BuildContext context) =>
      MediaQuery.paddingOf(context).top + kToolbarHeight + 8;

  /// 带 AppBar 的页面统一内边距。
  static EdgeInsets pagePadding(BuildContext context) => EdgeInsets.fromLTRB(
        paddingPage,
        topInsetWithAppBar(context),
        paddingPage,
        32,
      );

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
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.zero,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      appBarTheme: const AppBarTheme(
        // 透明 AppBar：不把背景色画到状态栏区域，状态栏全程透明；
        // 内容靠 extendBodyBehindAppBar + pagePadding 避开工具栏。
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: lightOverlayStyle,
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
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.zero,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: darkOverlayStyle,
        titleTextStyle: TextStyle(
            fontSize: 28, fontWeight: FontWeight.w700, color: _darkText),
      ),
    );
  }
}
