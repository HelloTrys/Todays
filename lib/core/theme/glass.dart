import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:todays/core/theme/app_theme.dart';

/// Liquid Glass 基础组件与工具。
///
/// - [GlassCard]：磨玻璃卡片。blur > 0 时用 BackdropFilter 做真实模糊
///   （只用于静态 / 少量表面：设置卡片、统计卡片、弹窗、引导插画）；
///   blur == 0 时只用半透明底色 + 描边 + 顶部高光（滚动列表里的卡片
///   用这个，不做实时模糊，低端机滚动也不卡）。
/// - [GlassIconBox]：行首图标统一规格：44×44 圆角 14 盒子 + 22 字形。
/// - [glassAppBarBackground]：磨玻璃导航栏背景，给 AppBar 的
///   flexibleSpace 用，内容滚动到导航栏下方时呈现 iOS 式毛玻璃。
/// - [showGlassDialog]：磨玻璃弹窗：整层轻微模糊 + 半透明对话框。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.blur = AppTheme.glassBlur,
    this.radius,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// 模糊半径；0 表示不做 BackdropFilter（滚动列表用）。
  final double blur;
  final double? radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(radius ?? AppTheme.radiusCard);
    final fill = BoxDecoration(
      borderRadius: borderRadius,
      color: isDark
          ? const Color(0xFF1C1C1E).withOpacity(0.55)
          : Colors.white.withOpacity(0.55),
      border: Border.all(
        color: isDark
            ? Colors.white.withOpacity(0.14)
            : Colors.white.withOpacity(0.7),
        width: 1,
      ),
      // 顶部高光：上亮下暗，玻璃的通透感主要来自这一层。
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          isDark
              ? Colors.white.withOpacity(0.10)
              : Colors.white.withOpacity(0.45),
          isDark
              ? Colors.white.withOpacity(0.02)
              : Colors.white.withOpacity(0.05),
        ],
      ),
    );
    Widget inner = Container(
      decoration: fill,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    );
    if (blur > 0) {
      inner = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: inner,
        ),
      );
    }
    if (onTap != null) {
      inner = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: onTap,
          child: inner,
        ),
      );
    }
    // 阴影放在最外层，避免被 ClipRRect 裁掉。
    return Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.35)
                : Colors.black.withOpacity(0.07),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: inner,
    );
  }
}

/// 行首图标统一规格：44×44 圆角 14 盒子 + 22 字形，全 App 同一行
/// 类型的图标（设置页、时光胶囊、插件管理）都用这个，大小不再各异。
class GlassIconBox extends StatelessWidget {
  const GlassIconBox({super.key, required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: accent.withOpacity(isDark ? 0.20 : 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withOpacity(isDark ? 0.12 : 0.5),
          width: 1,
        ),
      ),
      child: Icon(icon, size: 22, color: accent),
    );
  }
}

/// 磨玻璃导航栏背景：给 AppBar 的 flexibleSpace 用。
Widget glassAppBarBackground(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return ClipRect(
    child: BackdropFilter(
      filter: ImageFilter.blur(
        sigmaX: AppTheme.glassBlur,
        sigmaY: AppTheme.glassBlur,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1C1C1E).withOpacity(0.45)
              : Colors.white.withOpacity(0.45),
          border: Border(
            bottom: BorderSide(
              color: isDark
                  ? Colors.white.withOpacity(0.10)
                  : Colors.white.withOpacity(0.6),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 磨玻璃弹窗：与 showDialog 同签名，整层先做一层轻微模糊，
/// 对话框本身再由 dialogTheme 给半透明底色 + 圆角 + 描边。
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: Colors.black.withOpacity(0.25),
    builder: (context) => BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: builder(context),
    ),
  );
}
