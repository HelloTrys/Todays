import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Todays 主题（2026-12-08 按 Apple WWDC 2025 Liquid Glass 规则 +
/// Day One / Apple Journal 极简共识推倒重做）。
///
/// 设计语言：
/// - 背景：不透明纯色（亮色 #F2F2F7 / 深色纯黑），上一版全 App 渐变已删；
///   脚手架底色不透明，内容卡片不再需要透出背景来“显玻璃”。
/// - 内容层卡片：纯白（深色下 #1C1C1E）不透明面 + 圆角 18 + 极淡阴影 /
///   细边框，见 glass.dart 的 [PlainCard]；滚动内容里没有任何
///   BackdropFilter，玻璃只留在导航层（导航栏，见 glass.dart 的
///   NavGlassBackground），且只在滚动越过阈值后挂载。
/// - 主色仍用蓝色 #007AFF，只用在主按钮、今日标记、选中态上，不到处着色。
/// - 正文行高放宽到 1.6，字阶三级分明：大标题 28 / 正文 16 / 辅助 12-13。
///
/// 对齐基线（全 App 统一）：
/// - 页面横向边距一律 [paddingPage]（20）；
/// - 卡片内边距一律 [paddingCard]（16），卡片自身 margin 为 0；
/// - 行首图标统一 44×44 圆角盒子 + 22 字形（glass.dart 的
///   IconBox），标题 16/500、副标题 13，尾部控件对齐同一基线。
class AppTheme {
  AppTheme._();

  static const double radiusCard = 18;
  static const double radiusButton = 16;
  static const double radiusDialog = 20;
  static const double paddingPage = 20;
  static const double paddingCard = 16;

  /// 行首图标与设置行统一规格：图标盒 44、字形 22、行高至少 64
  /// （上下内边距各 10），右侧控件统一在 44 高的区域内垂直居中。
  static const double iconBoxSize = 44;
  static const double iconBoxRadius = 14;
  static const double iconGlyphSize = 22;
  static const double settingsRowMinHeight = 64;
  static const double settingsRowVerticalPadding = 10;
  static const double settingsTrailingHeight = 44;
  static const double settingsChevronSize = 20;

  /// 按钮统一规格：普通按钮高 48、圆角 16；设置行内紧凑按钮
  /// 高 36、圆角 12，避免把 64 高的设置行撑高。
  static const double buttonHeight = 48;
  static const double compactButtonHeight = 36;
  static const double compactButtonRadius = 12;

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

  static const Color _lightScaffold = Color(0xFFF2F2F7);
  static const Color _lightSurface = Colors.white;
  static const Color _lightText = Color(0xFF1C1C1E);
  static const Color _lightSecondaryText = Color(0xFF8E8E93);
  static const Color _accent = Color(0xFF007AFF);

  static const Color _darkScaffold = Colors.black;
  static const Color _darkSurface = Color(0xFF1C1C1E);
  static const Color _darkText = Color(0xFFF2F2F7);
  static const Color _darkSecondaryText = Color(0xFF8E8E93);

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: _lightScaffold,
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
        bodyLarge: TextStyle(fontSize: 16, height: 1.6, color: _lightText),
        bodyMedium: TextStyle(fontSize: 14, height: 1.6, color: _lightText),
        bodySmall: TextStyle(fontSize: 12, color: _lightSecondaryText),
      ),
      cardTheme: CardTheme(
        color: _lightSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: Colors.black.withOpacity(0.06)),
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: _lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
          side: BorderSide(color: Colors.black.withOpacity(0.06)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: _lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.black.withOpacity(0.06)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: const Color(0xFFEFEFF4),
        selectedColor: const Color(0xFFDBEAFB),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.black.withOpacity(0.06)),
        ),
        side: BorderSide(color: Colors.black.withOpacity(0.06)),
        labelStyle: const TextStyle(fontSize: 14, color: _lightText),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF2F2F7),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: _lightSecondaryText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.black.withOpacity(0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.black.withOpacity(0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _accent, width: 1.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: _lightSurface,
          side: BorderSide(color: Colors.black.withOpacity(0.12)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          foregroundColor: _accent,
          minimumSize: const Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          elevation: 0,
          minimumSize: const Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          minimumSize: const Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      switchTheme: const SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: _lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: _lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF1C1C1E).withOpacity(0.95),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentTextStyle: const TextStyle(color: Colors.white),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: _lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(radiusDialog)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.black.withOpacity(0.08),
        thickness: 1,
      ),
      listTileTheme: const ListTileThemeData(
        // 左右 20：与全页边距基线对齐。之前是 EdgeInsets.zero，导致
        // 底部选项单（主题/每周起始日）里的文字直接贴到弹窗边缘。
        contentPadding: EdgeInsets.symmetric(horizontal: 20),
        minTileHeight: settingsRowMinHeight,
        horizontalTitleGap: 12,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: _lightText,
        ),
        subtitleTextStyle: TextStyle(fontSize: 13, color: _lightSecondaryText),
      ),
      appBarTheme: const AppBarTheme(
        // 透明 AppBar：导航栏底色由各页 flexibleSpace 的
        // NavGlassBackground 提供（顶部不透明，滚动越过阈值后才挂玻璃）；
        // elevation / scrolledUnderElevation 均为 0：玻璃表面不带
        // Material 阴影，阴影不再是滚动闪烁的来源之一。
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
      scaffoldBackgroundColor: _darkScaffold,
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
        bodyLarge: TextStyle(fontSize: 16, height: 1.6, color: _darkText),
        bodyMedium: TextStyle(fontSize: 14, height: 1.6, color: _darkText),
        bodySmall: TextStyle(fontSize: 12, color: _darkSecondaryText),
      ),
      cardTheme: CardTheme(
        color: _darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: Colors.white.withOpacity(0.10)),
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: _darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
          side: BorderSide(color: Colors.white.withOpacity(0.10)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: _darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.10)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: const Color(0xFF2C2C2E),
        selectedColor: const Color(0xFF0A2A4A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withOpacity(0.10)),
        ),
        side: BorderSide(color: Colors.white.withOpacity(0.10)),
        labelStyle: const TextStyle(fontSize: 14, color: _darkText),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF2C2C2E),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: _darkSecondaryText),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: _accent, width: 1.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: _darkSurface,
          side: BorderSide(color: Colors.white.withOpacity(0.16)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          foregroundColor: _accent,
          minimumSize: const Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          elevation: 0,
          minimumSize: const Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusButton),
          ),
          minimumSize: const Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      switchTheme: const SwitchThemeData(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: _darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusDialog),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: _darkSurface,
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
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: _darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(radiusDialog)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: Colors.white.withOpacity(0.12),
        thickness: 1,
      ),
      listTileTheme: const ListTileThemeData(
        // 左右 20：与全页边距基线对齐。之前是 EdgeInsets.zero，导致
        // 底部选项单（主题/每周起始日）里的文字直接贴到弹窗边缘。
        contentPadding: EdgeInsets.symmetric(horizontal: 20),
        minTileHeight: settingsRowMinHeight,
        horizontalTitleGap: 12,
        titleTextStyle: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: _darkText,
        ),
        subtitleTextStyle: TextStyle(fontSize: 13, color: _darkSecondaryText),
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
