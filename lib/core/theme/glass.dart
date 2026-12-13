import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/motion.dart';

/// 导航层玻璃 + 内容层纯色面（2026-12-08 按 Apple WWDC 2025 Liquid Glass
/// 官方规则推倒重做，上一版把玻璃糊满内容卡片是明确禁止的用法）。
///
/// 规则（只允许以下用法，其余一律不用玻璃）：
/// - 玻璃只用在导航层：floating 在内容之上的导航栏（[NavGlassBackground]）、
///   悬浮按钮、弹窗、菜单。绝不叠加玻璃，Regular 与 Clear 不混用。
/// - 内容层（日历面板、日记卡片、统计卡片、设置分组、编辑器正文区、
///   引导插画）一律用不透明纯色面 [PlainCard]：纯白（深色下 #1C1C1E）
///   + 圆角 18 + 极淡阴影 / 细边框，滚动内容里没有任何 BackdropFilter。
/// - 弹窗一律用不透明对话框（[showAppDialog] 只是 showDialog 的薄封装，
///   不再整层 BackdropFilter），避免多一层 saveLayer。
///
/// 滚动闪烁 bug 的修法（根因见 [ScrollGlass]）：
/// - BackdropFilter 每次滚动都要 saveLayer + 全幅高斯模糊重算，滚动时
///   backdrop 每帧都在变、无法缓存，导致阴影/模糊闪烁、掉帧；
/// - 所以滚动内容里彻底不要 BackdropFilter；导航栏的玻璃只在滚动超过
///   阈值后才挂载 BackdropFilter（[ScrollGlass] 在阈值处一次性切换，
///   不逐像素 rebuild），回到顶部时把 BackdropFilter 整个从树里移除
///   （sigma 设 0 也会继续占 layer，关不掉）；
/// - 玻璃表面去掉 Material 默认阴影 elevation（AppBar elevation /
///   scrolledUnderElevation 均为 0，见 app_theme.dart）；
/// - 玻璃层包 RepaintBoundary 隔离重绘。
///
/// 已删除的上一版组件：GlassCard（含 blur 参数的 BackdropFilter 卡片）、
/// glassAppBarBackground（无条件常挂 BackdropFilter 的导航栏背景）、
/// showGlassDialog（整层模糊弹窗）。行首图标盒子改名 [IconBox]，
/// 规格不变（44×44 圆角 14 + 22 字形），底色改为不透明 tint。
class PlainCard extends StatelessWidget {
  const PlainCard({
    super.key,
    required this.child,
    this.padding,
    this.radius,
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? radius;
  final VoidCallback? onTap;

  /// 覆盖默认面色（仅用于引导插画里嵌套的小面板等少数场景）。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(radius ?? AppTheme.radiusCard);
    final surface = color ?? (isDark ? const Color(0xFF1C1C1E) : Colors.white);
    final border = Border.all(
      color: isDark
          ? Colors.white.withOpacity(0.10)
          : Colors.black.withOpacity(0.06),
      width: 1,
    );
    // 极淡阴影：只做一层、 blur 小、透明度低；滚动时它是静态
    // BoxDecoration，不经过 saveLayer / 模糊重算，不会闪烁。
    final shadow = [
      BoxShadow(
        color: Colors.black.withOpacity(isDark ? 0.30 : 0.05),
        blurRadius: 12,
        offset: const Offset(0, 4),
      ),
    ];
    final content =
        padding == null ? child : Padding(padding: padding!, child: child);
    if (onTap == null) {
      return Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: borderRadius,
          border: border,
          boxShadow: shadow,
        ),
        child: content,
      );
    }
    return PressableScale(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: border,
          boxShadow: shadow,
        ),
        child: Material(
          color: surface,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: content),
        ),
      ),
    );
  }
}

/// 行首图标统一规格：44×44 圆角 14 盒子 + 22 字形，全 App 同一行
/// 类型的图标（设置页、时光胶囊、插件管理）都用这个，大小不再各异。
/// 底色是不透明 tint（主色 alphaBlend 到面色上），不是半透明玻璃。
class IconBox extends StatelessWidget {
  const IconBox({super.key, required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    return Container(
      width: AppTheme.iconBoxSize,
      height: AppTheme.iconBoxSize,
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          accent.withOpacity(isDark ? 0.22 : 0.12),
          surface,
        ),
        borderRadius: BorderRadius.circular(AppTheme.iconBoxRadius),
      ),
      child: Icon(icon, size: AppTheme.iconGlyphSize, color: accent),
    );
  }
}

/// 滚动阈值开关：导航栏玻璃的挂载控制器。
///
/// - 持有页面的 [ScrollController]（页面把自己的 ListView 接到它上面）；
/// - [scrolled] 只在滚动越过 / 回落到 [threshold]（默认 12 逻辑像素）
///   的瞬间翻转一次，不逐像素 rebuild；
/// - [NavGlassBackground] 监听它：未滚动时树里完全没有 BackdropFilter，
///   越过阈值后才一次性挂载，回到顶部时整个移除。
class ScrollGlass {
  ScrollGlass({this.threshold = 12.0}) {
    controller.addListener(_onScroll);
  }

  final double threshold;
  final ScrollController controller = ScrollController();
  final ValueNotifier<bool> scrolled = ValueNotifier(false);

  void _onScroll() {
    if (!controller.hasClients) return;
    final past = controller.offset > threshold;
    if (past != scrolled.value) scrolled.value = past;
  }

  void dispose() {
    controller.dispose();
    scrolled.dispose();
  }
}

/// 导航栏玻璃背景：给 AppBar 的 flexibleSpace 用，且只在导航层出现。
///
/// - 未滚动：返回不透明底色容器，树里没有 BackdropFilter；
/// - 已滚动：一次性挂载单层 BackdropFilter（Regular 效果，sigma 12，
///   不与任何其他玻璃叠加），外包 RepaintBoundary 隔离重绘；
/// - 全程无 elevation / 无 Material 阴影（AppBarTheme 已设 elevation 0、
///   scrolledUnderElevation 0），阴影不再是忽现忽灭的来源。
class NavGlassBackground extends StatelessWidget {
  const NavGlassBackground({super.key, required this.scrolled});

  /// [ScrollGlass.scrolled]：滚动是否越过阈值。
  final ValueListenable<bool> scrolled;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: scrolled,
      builder: (context, isScrolled, _) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        if (!isScrolled) {
          return Container(
            color: Theme.of(context).scaffoldBackgroundColor,
          );
        }
        return RepaintBoundary(
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                decoration: BoxDecoration(
                  // 面色接近不透明，避免透出暗色遮罩后发灰；只保留
                  // 轻微玻璃感，与卡片白 / 深色卡片面协调。
                  color: (isDark ? const Color(0xFF242426) : Colors.white)
                      .withOpacity(0.92),
                  border: Border(
                    bottom: BorderSide(
                      color: isDark
                          ? Colors.white.withOpacity(0.10)
                          : Colors.black.withOpacity(0.06),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 弹窗：与 showDialog 同签名；对话框本身由 dialogTheme 给不透明底色
/// + 圆角，不再整层 BackdropFilter（上一版 showGlassDialog 的做法已删）。
///
/// 2026-12-10 小幅追加（只在导航层，不碰滚动内容）：
/// - [GlassPanel]：给底部弹出层、自定义对话框用的单层玻璃面板；
/// - [showGlassBottomSheet]：设置页两个底部弹出层的玻璃版封装；
/// - [GlassFabShell]：FAB 的单层玻璃外壳（FAB 背景改半透明主色）。
/// 弹层/对话框打开期间背后的页面是静止的，backdrop 不逐帧变化，
/// 不会重现 2026-12-08 的滚动闪烁；面板内部滚动的滚轮画在滤镜之上，
/// 保持清晰。FAB 的滤镜不滚动、不逐帧重建，只在内容从背后滑过时
/// 由系统重算一次小区域模糊，外包 RepaintBoundary 隔离重绘。
/// 玻璃面板：单层 BackdropFilter + 半透明面色 + 细边框。
///
/// 只给浮在静止内容之上的导航层小面板用（底部弹出层、自定义对话框）：
/// 弹层打开期间背后的页面不动，backdrop 不逐帧变化；面板内部滚动的
/// 内容（年份滚轮、时间滚轮）画在滤镜之上，保持清晰。圆角由调用方
/// 传入，与被包控件的形状保持一致（弹窗用 radiusDialog，底部弹出层
/// 只圆顶角）。绝不在滚动内容、内容卡片里用。
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.borderRadius,
    required this.child,
    this.sigma = 16,
  });

  final BorderRadiusGeometry borderRadius;
  final Widget child;

  /// 模糊强度：对话框 16、底部弹出层 18。
  final double sigma;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // 底部表单 / 弹窗面色调亮：亮色近纯白、深色用比卡片略亮的
    // #242426，并把不透明度提到 0.96。旧值 0.82 会透出黑色遮罩，
    // 语言 / 主题选项单因此发暗发灰；现在只留很轻的玻璃层次。
    final surface = isDark ? const Color(0xFF242426) : Colors.white;
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: Container(
            decoration: BoxDecoration(
              color: surface.withOpacity(0.96),
              border: Border.all(
                color: isDark
                    ? Colors.white.withOpacity(0.14)
                    : Colors.black.withOpacity(0.05),
              ),
              borderRadius: borderRadius,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 玻璃底部弹出层：showModalBottomSheet 的薄封装。
///
/// 路由背景透明、elevation 0；内容包进 [GlassPanel]（顶部圆角
/// radiusDialog，与主题 bottomSheet 形状一致）。只替换设置页现有的
/// 两个底部弹出层（选项单、提醒时间滚轮）。
Future<T?> showGlassBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    // 遮罩调淡，避免把近白的表单面衬得发灰。
    barrierColor: Colors.black.withOpacity(0.16),
    elevation: 0,
    builder: (context) => GlassPanel(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(AppTheme.radiusDialog),
      ),
      sigma: 18,
      child: builder(context),
    ),
  );
}

/// FAB 玻璃外壳：只包一层 BackdropFilter，不给 FAB 自己加面色——
/// 透出来的模糊靠调用方把 FAB 的 backgroundColor 设成半透明主色
/// （0.86），形状与主题 FAB 一致（radiusDialog）。FAB 浮在滚动内容
/// 之上，但滤镜本身不滚动、不逐帧重建，外包 RepaintBoundary 隔离重绘。
class GlassFabShell extends StatelessWidget {
  const GlassFabShell({super.key, required this.child, this.sigma = 10});

  final Widget child;

  /// 模糊强度：FAB 面积小，10 就够了。
  final double sigma;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusDialog),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: child,
        ),
      ),
    );
  }
}

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final reduce = AppMotion.reduceMotion(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withOpacity(0.18),
    transitionDuration: reduce ? Duration.zero : AppMotion.normal,
    pageBuilder: (context, animation, secondaryAnimation) => builder(context),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved =
          CurvedAnimation(parent: animation, curve: AppMotion.curve);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// 页面转场：淡入 + 轻微右滑（280ms，easeOutCubic），全 App 统一。
///
/// 比默认 MaterialPageRoute 的全幅滑动更轻，不抢内容本身的风头。
Future<T?> pushPage<T>(BuildContext context, Widget page) {
  final reduce = AppMotion.reduceMotion(context);
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 280),
      reverseTransitionDuration:
          reduce ? Duration.zero : const Duration(milliseconds: 240),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    ),
  );
}

/// 列表项一次性入场动效：淡入 + 轻微上浮（220ms）。
///
/// 只在同一个 key 第一次出现时播一次（用静态集合记住已播过的 key），
/// 滚动回来时不再重播，避免列表上下翻时反复闪动。
class EntranceItem extends StatefulWidget {
  const EntranceItem({
    super.key,
    required this.itemKey,
    required this.child,
    this.index = 0,
  });

  final String itemKey;
  final Widget child;

  /// 列表序号：入场按序号错开 40ms（上限 5 级），营造顺滑层次。
  final int index;

  static final Set<String> _shown = {};

  @override
  State<EntranceItem> createState() => _EntranceItemState();
}

class _EntranceItemState extends State<EntranceItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;

  @override
  void initState() {
    super.initState();
    final firstTime = EntranceItem._shown.add(widget.itemKey);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _opacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _offset = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    if (firstTime) {
      final delay = Duration(milliseconds: 40 * (widget.index.clamp(0, 5)));
      if (delay == Duration.zero) {
        _controller.forward();
      } else {
        Future<void>.delayed(delay, () {
          if (mounted) _controller.forward();
        });
      }
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotion(context)) return widget.child;
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}
