import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Liquid Glass（iOS 液态磨玻璃）主题。
///
/// 设计语言：
/// - 背景：全 App 一层柔和渐变（亮色冷白蓝 / 深色深蓝灰），见
///   [scaffoldGradient]，由 app.dart 包在导航栈外层；脚手架底色透明，
///   渐变透出来；
/// - 玻璃表面：半透明底色 + 1px 浅色描边 + 顶部高光渐变 + 柔和阴影，
///   圆角加大（卡片 24、按钮 16、弹窗 28）；
/// - 模糊只用在静态 / 少量表面（设置卡片、统计卡片、弹窗、导航栏、
///   引导插画），滚动列表里的卡片只用半透明底色 + 描边（不做
///   BackdropFilter），避免低端机滚动卡顿；真实模糊见 glass.dart
///   的 [GlassCard]。
///
/// 对齐基线（全 App 统一）：
/// - 页面横向边距一律 [paddingPage]（20）；
/// - 卡片内边距一律 [paddingCard]（16），卡片自身 margin 为 0；
/// - 行首图标统一 44×44 圆角盒子 + 22 字形（glass.dart 的
///   GlassIconBox），标题 16/500、副标题 13，尾部控件对齐同一基线。
class AppTheme {
  AppTheme._();

  static const double radiusCard = 24;
  static const double radiusButton = 16;
  static const double radiusDialog = 28;
  static const double paddingPage = 20;
  static const double paddingCard = 16;

  /// 玻璃模糊半径：静态表面 12，大面积插画 16；滚动列表用 0。
  static const double glassBlur = 12;
  static const double glassBlurLarge = 16;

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

  /// 全 App 背景渐变：亮色冷白蓝，深色深蓝灰。
  static LinearGradient scaffoldGradient(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF10141D), Color(0xFF0B0E14), Color(0xFF090B10)],
      );
    }
    return const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFF7F9FF), Color(0xFFEFF3FA), Color(0xFFE8EEF7)],
    );
  }

  static const Color _lightSurface = Colors.white;
  static const Color _lightText = Color(0xFF1C1C1E);
  static const Color _lightSecondaryText = Color(0xFF8E8E93);
  static const Color _accent = Color(0xFF007AFF);

  static const Color _darkSurface = Color(0xFF1C1C1E);
  static const Color _darkText = Color(0xFFF2F2F7);
  static const Color _darkSecondaryText = Color(0xFF8E8E93);

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      // 透明底色：app.dart 外层的渐变透出来，全 App 共用一层背景。
      scaffoldBackgroundColor: Colors.transparent,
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
        color: Colors.white.withOpacity(0.55),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: Colors.white.withOpacity(0.7)),
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: Colors.white.withOpacity(0.78),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
          side: BorderSide(color: Colors.white.withOpacity(0.7)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white.withOpacity(0.78),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.7)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white.withOpacity(0.5),
        selectedColor: _accent.withOpacity(0.25),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.6)),
        ),
        side: BorderSide(color: Colors.white.withOpacity(0.6)),
        labelStyle: const TextStyle(fontSize: 14, color: _lightText),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withOpacity(0.6),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: _lightSecondaryText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.7)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.7)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _accent, width: 1.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white.withOpacity(0.5),
          side: BorderSide(color: Colors.white.withOpacity(0.7)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          foregroundColor: _accent,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          elevation: 0,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: _accent.withOpacity(0.92),
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withOpacity(0.35)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white.withOpacity(0.88),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: Colors.white.withOpacity(0.88),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF1C1C1E).withOpacity(0.88),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentTextStyle: const TextStyle(color: Colors.white),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.white.withOpacity(0.78),
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(radiusDialog)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.black.withOpacity(0.08),
        thickness: 1,
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.zero,
      ),
      appBarTheme: const AppBarTheme(
        // 透明 AppBar：不把背景色画到状态栏区域，状态栏全程透明；
        // 磨玻璃质感由各页 flexibleSpace 的 glassAppBarBackground 提供，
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
      scaffoldBackgroundColor: Colors.transparent,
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
        color: const Color(0xFF1C1C1E).withOpacity(0.55),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: Colors.white.withOpacity(0.14)),
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: const Color(0xFF1C1C1E).withOpacity(0.78),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
          side: BorderSide(color: Colors.white.withOpacity(0.14)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: const Color(0xFF1C1C1E).withOpacity(0.78),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.14)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white.withOpacity(0.10),
        selectedColor: _accent.withOpacity(0.30),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.14)),
        ),
        side: BorderSide(color: Colors.white.withOpacity(0.14)),
        labelStyle: const TextStyle(fontSize: 14, color: _darkText),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withOpacity(0.08),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: _darkSecondaryText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.14)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.14)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _accent, width: 1.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white.withOpacity(0.08),
          side: BorderSide(color: Colors.white.withOpacity(0.14)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          foregroundColor: _accent,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          elevation: 0,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: _accent.withOpacity(0.92),
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withOpacity(0.35)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: const Color(0xFF1C1C1E).withOpacity(0.88),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: const Color(0xFF1C1C1E).withOpacity(0.88),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Colors.white.withOpacity(0.16),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentTextStyle: const TextStyle(color: _darkText),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: const Color(0xFF1C1C1E).withOpacity(0.78),
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(radiusDialog)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.white.withOpacity(0.12),
        thickness: 1,
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.zero,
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
