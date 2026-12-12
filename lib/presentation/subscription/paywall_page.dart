import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/l10n/app_strings.dart';

/// 打开付费墙。[gate] 为 true 时是过期拦截页：
/// 订阅成功直接放行，点右上角原有的叉则只读进入
/// （返回 true 表示只读进入）。
Future<bool?> showPaywall(BuildContext context, {bool gate = false}) {
  return pushPage<bool>(context, PaywallPage(gate: gate));
}

/// 写入类功能入口守卫：试用/已订阅/开发者模式直接放行；
/// 未激活或只读时弹付费墙。用户在付费墙手动激活试用或
/// 订阅成功后，回来直接放行这一次操作。
Future<bool> guardWrite(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final state = container.read(entitlementProvider);
  if (state.canWrite) return true;
  await showPaywall(context);
  return container.read(entitlementProvider).canWrite;
}

/// 订阅页：参考大型软件订阅页的一屏范式——
/// 顶部简洁标题与一句价值主张，方形方案卡横向并列可左右
/// 滑动，权益清单简洁列在卡片下方，底部固定主按钮与恢复
/// 入口，右上角只有一个叉关闭，条款小字在最底部。
///
/// 7 天试用必须手动激活：未激活时主按钮是“手动激活”，
/// 点击确认当天才起算；未激活可点叉只读浏览，不自动倒计时。
class PaywallPage extends ConsumerStatefulWidget {
  const PaywallPage({super.key, this.gate = false, this.onReadOnlyEnter});

  /// 过期拦截模式：点右上角叉只读进入。
  final bool gate;

  /// 拦截页作为根页面时点叉只读进入的回调（不能 pop 时用）。
  final VoidCallback? onReadOnlyEnter;

  @override
  ConsumerState<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends ConsumerState<PaywallPage> {
  static const _plans = [SubscriptionPlan.yearly, SubscriptionPlan.monthly];

  SubscriptionPlan _selected = SubscriptionPlan.yearly;
  bool _busy = false;
  StreamSubscription<SubscriptionNotice>? _noticeSub;

  /// 方形方案卡横向滑动：viewportFraction 让两张卡并列可见，
  /// 向左滑切到月付，向右滑回年付，停稳后同步选中态。
  final _planController = PageController(viewportFraction: 0.54);

  @override
  void initState() {
    super.initState();
    _noticeSub =
        ref.read(entitlementProvider.notifier).notices.listen(_onNotice);
  }

  @override
  void dispose() {
    _noticeSub?.cancel();
    _planController.dispose();
    super.dispose();
  }

  void _onNotice(SubscriptionNotice notice) {
    if (!mounted) return;
    final s = AppStrings.of(context);
    final message = switch (notice) {
      SubscriptionNotice.purchaseSuccess => s.purchaseSuccess,
      SubscriptionNotice.purchaseCancelled => s.purchaseCancelled,
      SubscriptionNotice.purchaseFailed => s.purchaseFailed,
      SubscriptionNotice.purchasePending => s.purchasePending,
      SubscriptionNotice.restoreDone => s.restoreDone,
      SubscriptionNotice.restoreNone => s.restoreNone,
      SubscriptionNotice.storeUnavailable => s.storeUnavailable,
    };
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    if (notice == SubscriptionNotice.purchaseSuccess ||
        notice == SubscriptionNotice.restoreDone) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(false);
      }
    }
  }

  /// 右上角原有的叉：普通付费墙直接关闭；过期拦截页关闭后
  /// 只读进入。页面上只有一个叉，不再设“继续使用”按钮。
  void _close() {
    if (widget.gate) {
      if (widget.onReadOnlyEnter != null) {
        widget.onReadOnlyEnter!();
      } else {
        Navigator.of(context).pop(true);
      }
    } else {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _activateTrial() async {
    setState(() => _busy = true);
    await ref.read(entitlementProvider.notifier).activateTrial();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).trialActivated)),
      );
    // 激活成功后关闭付费墙直接使用；拦截页根页面则走回调
    // 切到首页（此时已是试用全功能，不是只读）。
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(false);
    } else {
      widget.onReadOnlyEnter?.call();
    }
  }

  Future<void> _subscribe() async {
    setState(() => _busy = true);
    await ref.read(entitlementProvider.notifier).buy(_selected);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    await ref.read(entitlementProvider.notifier).restore();
    if (mounted) setState(() => _busy = false);
  }

  void _selectPlan(int index) {
    setState(() => _selected = _plans[index]);
  }

  void _tapPlan(int index) {
    _selectPlan(index);
    _planController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final entitlement = ref.watch(entitlementProvider);
    final now = DateTime.now();
    final notStarted = entitlement.status == EntitlementStatus.notStarted &&
        !entitlement.developerMode;

    final String subtitle;
    if (entitlement.developerMode) {
      subtitle = s.developerModeOn;
    } else {
      subtitle = switch (entitlement.status) {
        EntitlementStatus.subscribed => entitlement.subscriptionExpiresAt ==
                null
            ? s.subscribedSubtitle
            : '${s.subscribedSubtitle}\n'
                '${s.subscriptionExpiresOn(s.formatFull(entitlement.subscriptionExpiresAt!))}',
        EntitlementStatus.trial =>
          '${s.trialDaysLeft(entitlement.trialDaysLeft(now))} · '
              '${s.paywallSubtitleTrial}',
        EntitlementStatus.expiredReadOnly => s.trialEndedSubtitle,
        EntitlementStatus.notStarted => s.paywallSubtitleNotStarted,
      };
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // 一屏完成：内容不足一屏时居中排布，
                    // 小屏/大字体时才允许滚动兜底，不做长页面。
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                          AppTheme.paddingPage, 44, AppTheme.paddingPage, 20),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight - 64,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: Color.alphaBlend(
                                    theme.colorScheme.primary.withOpacity(
                                        theme.brightness == Brightness.dark
                                            ? 0.22
                                            : 0.12),
                                    theme.brightness == Brightness.dark
                                        ? const Color(0xFF1C1C1E)
                                        : Colors.white,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Icon(Icons.calendar_month,
                                    size: 30, color: theme.colorScheme.primary),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              s.paywallTitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 26, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              subtitle,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.45,
                                color: theme.textTheme.bodySmall?.color,
                              ),
                            ),
                            const SizedBox(height: 20),
                            // 方形方案卡：横向并列、左右滑动切换。
                            _PlanPager(
                              controller: _planController,
                              selected: _selected,
                              yearlyPrice: s.pricePerYear(
                                  entitlement.priceOf(SubscriptionPlan.yearly)),
                              monthlyPrice: s.pricePerMonth(entitlement
                                  .priceOf(SubscriptionPlan.monthly)),
                              onPageChanged: _selectPlan,
                              onTapPlan: _tapPlan,
                            ),
                            const SizedBox(height: 10),
                            _PlanDots(selectedIndex: _plans.indexOf(_selected)),
                            const SizedBox(height: 18),
                            // 权益清单精简为核心三条，列在卡片下方。
                            _FeatureRow(text: s.paywallFeatureWrite),
                            _FeatureRow(text: s.paywallFeatureMood),
                            _FeatureRow(
                                text: s.paywallFeatureLocal, last: true),
                            const SizedBox(height: 22),
                            // 底部主按钮：未激活先手动激活试用，
                            // 其余状态确认购买选中方案。
                            SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: _busy
                                    ? null
                                    : (notStarted
                                        ? _activateTrial
                                        : _subscribe),
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                        AppTheme.radiusButton),
                                  ),
                                  textStyle: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600),
                                ),
                                child: _busy
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : Text(notStarted
                                        ? s.startTrial
                                        : s.confirmPurchase),
                              ),
                            ),
                            const SizedBox(height: 10),
                            // 次级入口一行：未激活时可直接订阅，
                            // 恢复订阅始终保留；层级低于主按钮。
                            Row(
                              children: [
                                if (notStarted) ...[
                                  Expanded(
                                    child: SizedBox(
                                      height: AppTheme.buttonHeight,
                                      child: OutlinedButton(
                                        onPressed: _busy ? null : _subscribe,
                                        child: Text(s.subscribeDirectly),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                ],
                                Expanded(
                                  child: SizedBox(
                                    height: AppTheme.buttonHeight,
                                    child: OutlinedButton(
                                      onPressed: _busy ? null : _restore,
                                      child: Text(s.restorePurchase),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Text(
                              s.subscriptionTerms,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: theme.textTheme.bodySmall?.color,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            // 右上角原有的叉（全页只有一个）：关闭 / 只读进入。
            Positioned(
              top: 4,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close),
                tooltip: s.close,
                onPressed: _busy ? null : _close,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 方形方案卡横向分页：两张卡并列可见，左右滑动切换选中。
class _PlanPager extends StatelessWidget {
  const _PlanPager({
    required this.controller,
    required this.selected,
    required this.yearlyPrice,
    required this.monthlyPrice,
    required this.onPageChanged,
    required this.onTapPlan,
  });

  final PageController controller;
  final SubscriptionPlan selected;
  final String yearlyPrice;
  final String monthlyPrice;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onTapPlan;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 卡片为正方形：边长 = 分页宽度（viewportFraction 0.54）
        // 减去卡片左右各 6 的间距，
        // 两张并列、第二张露出大半，暗示可向左滑动。
        final cardSide = constraints.maxWidth * 0.54 - 12;
        return SizedBox(
          height: cardSide,
          child: PageView(
            controller: controller,
            onPageChanged: onPageChanged,
            children: [
              _PlanCard(
                title: s.planYearly,
                price: yearlyPrice,
                note: s.planYearlyNote,
                badge: s.yearlyBadge,
                selected: selected == SubscriptionPlan.yearly,
                onTap: () => onTapPlan(0),
              ),
              _PlanCard(
                title: s.planMonthly,
                price: monthlyPrice,
                note: s.planMonthlyNote,
                selected: selected == SubscriptionPlan.monthly,
                onTap: () => onTapPlan(1),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PlanDots extends StatelessWidget {
  const _PlanDots({required this.selectedIndex});

  final int selectedIndex;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == selectedIndex ? 18 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == selectedIndex ? primary : primary.withOpacity(0.25),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
      ],
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({required this.text, this.last = false});

  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 8),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline,
              size: 19, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

/// 正方形方案卡：选中态主色边框 + 浅底色 + 对勾，
/// 未选中实色卡片细边框；年付带“更划算”徽标。
class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.note,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final String title;
  final String price;
  final String note;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final surface = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final selectedSurface = Color.alphaBlend(
      primary.withOpacity(isDark ? 0.20 : 0.08),
      surface,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: AspectRatio(
        aspectRatio: 1,
        child: Material(
          color: selected ? selectedSurface : surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                border: Border.all(
                  color: selected
                      ? primary
                      : (isDark
                          ? Colors.white.withOpacity(0.10)
                          : Colors.black.withOpacity(0.08)),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 22,
                        color: selected
                            ? primary
                            : theme.textTheme.bodySmall?.color,
                      ),
                    ],
                  ),
                  if (badge != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: primary.withOpacity(isDark ? 0.24 : 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        badge!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: primary,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    price,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
