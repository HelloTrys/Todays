import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/l10n/app_strings.dart';

/// 打开付费墙。[gate] 为 true 时是过期拦截页：
/// 必须订阅或点“只读进入”才能继续（返回 true 表示只读进入）。
Future<bool?> showPaywall(BuildContext context, {bool gate = false}) {
  return pushPage<bool>(context, PaywallPage(gate: gate));
}

/// 写入类功能入口守卫：试用/已订阅/开发者模式直接放行；
/// 只读时弹付费墙并返回 false。所有写入入口统一走这里，
/// 不要在各页面散落判断。
Future<bool> guardWrite(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final state = container.read(entitlementProvider);
  if (state.canWrite) return true;
  await showPaywall(context);
  // 付费墙里刚订阅成功的话，回来直接放行这一次操作。
  return container.read(entitlementProvider).canWrite;
}

/// 订阅付费墙：试用状态、月付/年付两档、订阅与恢复购买。
///
/// 风格与锁屏一致：纯色背景、内容最大宽 400 居中、实色卡片
/// 圆角 18、按钮高 48 圆角 16。价格显示商店返回的本地化
/// 价格，拿不到时显示占位价（$4.99/月、$29.99/年）。
class PaywallPage extends ConsumerStatefulWidget {
  const PaywallPage({super.key, this.gate = false, this.onReadOnlyEnter});

  /// 过期拦截模式：显示“只读进入”，不显示关闭按钮。
  final bool gate;

  /// 拦截页作为根页面时点“只读进入”的回调（不能 pop 时用）。
  final VoidCallback? onReadOnlyEnter;

  @override
  ConsumerState<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends ConsumerState<PaywallPage> {
  SubscriptionPlan _selected = SubscriptionPlan.yearly;
  bool _busy = false;
  StreamSubscription<SubscriptionNotice>? _noticeSub;

  @override
  void initState() {
    super.initState();
    _noticeSub =
        ref.read(entitlementProvider.notifier).notices.listen(_onNotice);
  }

  @override
  void dispose() {
    _noticeSub?.cancel();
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
      // 订阅成功：拦截页直接放行，普通付费墙关闭回上一页。
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(false);
      }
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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final entitlement = ref.watch(entitlementProvider);
    final now = DateTime.now();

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
          '${s.trialDaysLeft(entitlement.trialDaysLeft(now))}\n'
              '${s.paywallSubtitleTrial}',
        EntitlementStatus.expiredReadOnly => s.trialEndedSubtitle,
        EntitlementStatus.notStarted => s.paywallSubtitleTrial,
      };
    }

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                      AppTheme.paddingPage, 24, AppTheme.paddingPage, 24),
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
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
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(Icons.calendar_month,
                            size: 36, color: theme.colorScheme.primary),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      s.paywallTitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 28, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: theme.textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 24),
                    PlainCard(
                      padding: const EdgeInsets.all(AppTheme.paddingCard),
                      child: Column(
                        children: [
                          _FeatureRow(text: s.paywallFeatureWrite),
                          _FeatureRow(text: s.paywallFeatureMood),
                          _FeatureRow(text: s.paywallFeatureExtras),
                          _FeatureRow(text: s.paywallFeatureLocal, last: true),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _PlanCard(
                      title: s.planYearly,
                      price: s.pricePerYear(
                          entitlement.priceOf(SubscriptionPlan.yearly)),
                      badge: s.yearlyBadge,
                      selected: _selected == SubscriptionPlan.yearly,
                      onTap: () =>
                          setState(() => _selected = SubscriptionPlan.yearly),
                    ),
                    const SizedBox(height: 12),
                    _PlanCard(
                      title: s.planMonthly,
                      price: s.pricePerMonth(
                          entitlement.priceOf(SubscriptionPlan.monthly)),
                      selected: _selected == SubscriptionPlan.monthly,
                      onTap: () =>
                          setState(() => _selected = SubscriptionPlan.monthly),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _subscribe,
                      child: Text(
                        entitlement.status == EntitlementStatus.notStarted
                            ? s.startTrial
                            : s.subscribeNow,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : _restore,
                      child: Text(s.restorePurchase),
                    ),
                    if (widget.gate) ...[
                      const SizedBox(height: 4),
                      OutlinedButton(
                        onPressed: () {
                          if (widget.onReadOnlyEnter != null) {
                            widget.onReadOnlyEnter!();
                          } else {
                            Navigator.of(context).pop(true);
                          }
                        },
                        child: Text(s.enterReadOnly),
                      ),
                    ] else if (entitlement.status ==
                            EntitlementStatus.trial ||
                        entitlement.status == EntitlementStatus.notStarted) ...[
                      const SizedBox(height: 4),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: Text(s.continueUsing),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      s.subscriptionTerms,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: theme.textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!widget.gate)
              Positioned(
                top: 4,
                right: 8,
                child: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: s.close,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ),
          ],
        ),
      ),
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
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline,
              size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 15)),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final String title;
  final String price;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return PlainCard(
      padding: const EdgeInsets.all(AppTheme.paddingCard),
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            selected
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            size: AppTheme.iconGlyphSize,
            color: selected ? primary : theme.textTheme.bodySmall?.color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    if (badge != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: primary.withOpacity(0.14),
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
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  price,
                  style: TextStyle(
                    fontSize: 15,
                    color: theme.textTheme.bodySmall?.color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
