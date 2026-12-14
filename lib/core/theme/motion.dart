import 'package:flutter/material.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';

/// 全 App 动效与加载占位（0.1.18 补齐）。
///
/// 原则：克制顺滑，不花哨；所有动画尊重系统「减少动态效果」
/// （MediaQuery.disableAnimations），开启时直接呈现终态。
/// 骨架屏只用在真有数据加载的地方（日记列表、统计、搜索结果、
/// 胶囊、插件、详情），灰色占位卡片按真实卡片尺寸排布，
/// 加载完成不跳版；不需要加载的地方不加。
class AppMotion {
  AppMotion._();

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration normal = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 320);
  static const Curve curve = Curves.easeOutCubic;

  static bool reduceMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  static Duration duration(BuildContext context, Duration d) =>
      reduceMotion(context) ? Duration.zero : d;
}

/// 出现/消失动画：淡入 + 轻微上浮 + 高度展开收起。
/// 横幅、提示条共用；visible=false 时收起占位，不留空隙。
class AnimatedAppear extends StatelessWidget {
  const AnimatedAppear({
    super.key,
    required this.visible,
    required this.child,
  });

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final d = AppMotion.duration(context, AppMotion.normal);
    return AnimatedSize(
      duration: d,
      curve: AppMotion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: d,
        switchInCurve: AppMotion.curve,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.08),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: visible
            ? KeyedSubtree(key: const ValueKey('shown'), child: child)
            : const SizedBox.shrink(key: ValueKey('hidden')),
      ),
    );
  }
}

/// 按压反馈：按下轻微缩小（0.985），松开回弹。
/// 给可点卡片与自定义按钮用；Material 按钮自带水波纹不叠加。
class PressableScale extends StatefulWidget {
  const PressableScale({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || AppMotion.reduceMotion(context)) {
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1.0,
        duration: AppMotion.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// 骨架占位块：灰色圆角块 + 微光扫过（shimmer）。
/// 尺寸由调用方按真实内容给定；减少动态效果时静止灰块。
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE4E4EA);
    final highlight =
        isDark ? const Color(0xFF3A3A3C) : const Color(0xFFF4F4F8);
    final borderRadius = BorderRadius.circular(widget.radius);
    if (AppMotion.reduceMotion(context)) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: base, borderRadius: borderRadius),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // 微光从左向右扫过：渐变位置随动画平移，克制不刺眼。
        final t = _controller.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment(-1.5 + 3 * t, 0),
              end: Alignment(-0.5 + 3 * t, 0),
              colors: [base, highlight, base],
              stops: const [0.35, 0.5, 0.65],
            ),
          ),
        );
      },
    );
  }
}

/// 日记卡片骨架：与 DiaryCard 同构（标题行 + 两行摘要），
/// 内边距 16、圆角 18，加载完成无布局跳动。
class DiaryCardSkeleton extends StatelessWidget {
  const DiaryCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlainCard(
      padding: EdgeInsets.all(AppTheme.paddingCard),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SkeletonBox(width: 140, height: 20, radius: 6),
              Spacer(),
              SkeletonBox(width: 40, height: 14, radius: 6),
            ],
          ),
          SizedBox(height: 12),
          SkeletonBox(height: 14, radius: 6),
          SizedBox(height: 8),
          SkeletonBox(width: 220, height: 14, radius: 6),
        ],
      ),
    );
  }
}

/// 日记列表骨架：三张占位卡，边距与真实列表一致。
class DiaryListSkeleton extends StatelessWidget {
  const DiaryListSkeleton({super.key, this.count = 3, this.topPadding = 4});

  final int count;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
          AppTheme.paddingPage, topPadding, AppTheme.paddingPage, 32),
      itemCount: count,
      itemBuilder: (context, index) => const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: DiaryCardSkeleton(),
      ),
    );
  }
}

/// 设置式行骨架：图标盒 + 标题/副标题，与胶囊/插件列表同构。
class RowListSkeleton extends StatelessWidget {
  const RowListSkeleton({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(AppTheme.paddingPage,
          AppTheme.topInsetWithAppBar(context), AppTheme.paddingPage, 32),
      itemCount: count,
      itemBuilder: (context, index) => const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: PlainCard(
          padding: EdgeInsets.symmetric(
              horizontal: AppTheme.paddingCard, vertical: 12),
          child: Row(
            children: [
              SkeletonBox(
                  width: AppTheme.iconBoxSize,
                  height: AppTheme.iconBoxSize,
                  radius: AppTheme.iconBoxRadius),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 150, height: 16, radius: 6),
                    SizedBox(height: 8),
                    SkeletonBox(width: 210, height: 13, radius: 6),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 统计页骨架：摘要行 + 分布条 + 年度图面板，与真实布局同构。
class StatsSkeleton extends StatelessWidget {
  const StatsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: AppTheme.pagePadding(context),
      children: [
        const Row(
          children: [
            Expanded(child: SkeletonBox(height: 76, radius: 18)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBox(height: 76, radius: 18)),
            SizedBox(width: 12),
            Expanded(child: SkeletonBox(height: 76, radius: 18)),
          ],
        ),
        const SizedBox(height: 20),
        const SkeletonBox(width: 160, height: 20, radius: 6),
        const SizedBox(height: 16),
        for (var i = 0; i < 5; i++) ...[
          const Row(
            children: [
              SkeletonBox(width: 56, height: 14, radius: 6),
              SizedBox(width: 12),
              Expanded(child: SkeletonBox(height: 8, radius: 4)),
              SizedBox(width: 12),
              SkeletonBox(width: 48, height: 14, radius: 6),
            ],
          ),
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 4),
        const SkeletonBox(width: 140, height: 20, radius: 6),
        const SizedBox(height: 12),
        const SkeletonBox(height: 180, radius: 18),
      ],
    );
  }
}

/// 详情页骨架：正文卡同构（日期/标题/正文行）。
class DetailSkeleton extends StatelessWidget {
  const DetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: AppTheme.pagePadding(context),
      children: const [
        PlainCard(
          padding: EdgeInsets.all(AppTheme.paddingCard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 120, height: 13, radius: 6),
              SizedBox(height: 14),
              SkeletonBox(width: 200, height: 26, radius: 8),
              SizedBox(height: 18),
              SkeletonBox(height: 15, radius: 6),
              SizedBox(height: 10),
              SkeletonBox(height: 15, radius: 6),
              SizedBox(height: 10),
              SkeletonBox(width: 240, height: 15, radius: 6),
              SizedBox(height: 10),
              SkeletonBox(width: 180, height: 15, radius: 6),
            ],
          ),
        ),
      ],
    );
  }
}

/// 首页横幅统一规格（公告 / 到期 / 试用 / 只读共用一套）：
/// 同圆角 18、同内边距（左 16 右 8 上下 12）、同 36 图标盒、
/// 同关闭按钮位置（右上角 36×36），与首页内容边距 20 对齐。
/// [actionLabel] 为右侧文字动作（如「去激活」「立即续费」），
/// [onClose] 非空时显示关闭按钮；整卡可点走 [onTap]。
class AppBanner extends StatelessWidget {
  const AppBanner({
    super.key,
    required this.icon,
    this.title,
    required this.body,
    this.actionLabel,
    this.onTap,
    this.onClose,
  });

  final IconData icon;
  final String? title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.paddingPage, 4, AppTheme.paddingPage, 8),
      child: PlainCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  accent.withOpacity(isDark ? 0.22 : 0.12),
                  isDark ? const Color(0xFF1C1C1E) : Colors.white,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (title != null) ...[
                    Text(title!,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                  ],
                  Text(body,
                      style: const TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w500)),
                ],
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(width: 8),
              Text(
                actionLabel!,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ],
            if (onClose != null)
              SizedBox(
                width: 36,
                height: 36,
                child: IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  color: theme.textTheme.bodySmall?.color,
                  onPressed: onClose,
                ),
              )
            else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
