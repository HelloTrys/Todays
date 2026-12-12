import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/infrastructure/subscription/activation.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// 订阅页三张方案卡：7 天免费试用 / 月付 / 年付。
enum _PlanChoice { trial, monthly, yearly }

/// 订阅页：参考大型软件订阅页的一屏范式——
/// 顶部简洁标题与一句价值主张，三张方形方案卡横向并列可
/// 左右滑动（试用/月付/年付），权益清单简洁列在卡片下方，
/// 底部一个正常大小的确认按钮（文字随选中卡变化），
/// 下方一张次级入口卡：输入激活码（已有兑换码开通）与
/// 恢复订阅（换机恢复已购/已激活权益）两行分开，
/// 右上角只有一个叉关闭，
/// 条款小字在最底部。不设“继续使用”按钮。
///
/// 渠道（见 SubscriptionChannelConfig）：爱发电渠道月付/年付
/// 确认按钮直接跳爱发电购买（不另设购买按钮），并显示
/// 输入激活码入口；月付/年付写明
/// 爱发电付款、到期手动续费；Play 渠道关闭爱发电入口，
/// 写明谷歌订阅自动续费（Play 政策要求数字商品走
/// Google Play Billing，不得引导外部付款）。
///
/// 7 天试用必须手动激活：未激活用户默认选中试用卡，
/// 点确认当天才起算；试用已结束的试用卡变灰不可选。
class PaywallPage extends ConsumerStatefulWidget {
  const PaywallPage({
    super.key,
    this.gate = false,
    this.onReadOnlyEnter,
    this.afdianEnabled = SubscriptionChannelConfig.afdianEnabled,
    this.openExternalUrl,
    this.initialActivationCode,
  });

  /// 过期拦截模式：点右上角叉只读进入。
  final bool gate;

  /// 拦截页作为根页面时点叉只读进入的回调（不能 pop 时用）。
  final VoidCallback? onReadOnlyEnter;

  /// 爱发电渠道开关（默认读渠道配置，测试可覆盖）。
  final bool afdianEnabled;

  /// 打开外部链接（默认 url_launcher，测试可注入替身）。
  final Future<bool> Function(Uri uri)? openExternalUrl;

  /// 深链预填的激活码（todays://activate?code= 解析结果，
  /// 见 parseActivationDeepLink）：打开页面即弹出输入框预填。
  final String? initialActivationCode;

  @override
  ConsumerState<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends ConsumerState<PaywallPage> {
  static const _choices = [
    _PlanChoice.trial,
    _PlanChoice.monthly,
    _PlanChoice.yearly,
  ];

  _PlanChoice _selected = _PlanChoice.yearly;
  int _pageIndex = 2;
  bool _busy = false;
  bool _userInteracted = false;
  bool _initialSelectionSynced = false;
  StreamSubscription<SubscriptionNotice>? _noticeSub;

  /// 方形方案卡横向滑动：viewportFraction 让相邻卡露出大半，
  /// 暗示可左右滑动，停稳后同步选中态（试用已结束的灰卡
  /// 滑到也不可选，选中态保持不变）。
  late final PageController _planController;

  @override
  void initState() {
    super.initState();
    final entitlement = ref.read(entitlementProvider);
    // 未激活默认选中试用卡；其余（试用中/已结束/已订阅）
    // 默认年付。权益还没加载完时先按试用卡占位，
    // 加载完在 build 里同步一次（用户没操作过才同步）。
    if (!entitlement.loaded ||
        entitlement.status == EntitlementStatus.notStarted) {
      _selected = _PlanChoice.trial;
      _pageIndex = 0;
    }
    _planController =
        PageController(viewportFraction: 0.54, initialPage: _pageIndex);
    _noticeSub =
        ref.read(entitlementProvider.notifier).notices.listen(_onNotice);
    // 打开订阅页时节流核对激活码状态 + 拉远程配置，
    // 都不阻塞页面，失败用本地状态/常量兜底。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(entitlementProvider.notifier);
      unawaited(notifier.refreshActivationStatus());
      unawaited(notifier.refreshRemoteConfig());
      if (widget.initialActivationCode != null && widget.afdianEnabled) {
        unawaited(_showActivationCodeDialog(
            initialCode: widget.initialActivationCode));
      }
    });
  }

  @override
  void dispose() {
    _noticeSub?.cancel();
    _planController.dispose();
    super.dispose();
  }

  /// 权益加载完成后同步默认选中（只同步一次、用户没操作过）；
  /// 试用已结束时若选中在试用卡，改选年付。
  void _syncInitialSelection(EntitlementState entitlement) {
    if (!entitlement.loaded || _userInteracted) return;
    final trialEnded = entitlement.trialEnded(DateTime.now());
    if (!_initialSelectionSynced) {
      _initialSelectionSynced = true;
      final target =
          entitlement.status == EntitlementStatus.notStarted && !trialEnded
              ? _PlanChoice.trial
              : _PlanChoice.yearly;
      if (target != _selected) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _userInteracted) return;
          setState(() {
            _selected = target;
            _pageIndex = _choices.indexOf(target);
          });
          if (_planController.hasClients) {
            _planController.jumpToPage(_pageIndex);
          }
        });
      }
    } else if (trialEnded && _selected == _PlanChoice.trial) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _selected = _PlanChoice.yearly);
      });
    }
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
    } else if (widget.onReadOnlyEnter != null) {
      widget.onReadOnlyEnter!();
    } else {
      // 页面关不掉时把选中切到年付，按钮变成确认订阅。
      _tapChoice(2);
    }
  }

  /// 确认按钮：选中试用卡激活试用；选中月付/年付时，
  /// 爱发电渠道跳爱发电买激活码，Play 渠道拉起谷歌订阅。
  Future<void> _confirm() async {
    switch (_selected) {
      case _PlanChoice.trial:
        await _activateTrial();
      case _PlanChoice.monthly:
      case _PlanChoice.yearly:
        if (widget.afdianEnabled) {
          await _openAfdian();
        } else {
          setState(() => _busy = true);
          await ref.read(entitlementProvider.notifier).buy(
                _selected == _PlanChoice.monthly
                    ? SubscriptionPlan.monthly
                    : SubscriptionPlan.yearly,
              );
          if (mounted) setState(() => _busy = false);
        }
    }
  }

  Future<void> _openAfdian() async {
    // 远程配置下发链接优先，拉不到用本地占位常量兜底。
    final uri = Uri.parse(
        ref.read(entitlementProvider).remoteConfig?.afdianPurchaseUrl ??
            SubscriptionChannelConfig.afdianPurchaseUrl);
    final opener = widget.openExternalUrl ??
        (Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);
    var ok = false;
    try {
      ok = await opener(uri);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).openLinkFailed)),
        );
    }
  }

  /// 恢复订阅：爱发电渠道打开恢复模式激活码弹窗
  /// （原码/订单号恢复并转移到本机），Play 渠道走商店恢复购买。
  Future<void> _restore() async {
    if (widget.afdianEnabled) {
      await _showActivationCodeDialog(restore: true);
      return;
    }
    setState(() => _busy = true);
    await ref.read(entitlementProvider.notifier).restore();
    if (mounted) setState(() => _busy = false);
  }

  void _onPageChanged(int index, {required bool trialEnded}) {
    _userInteracted = true;
    setState(() {
      _pageIndex = index;
      // 试用已结束的灰卡滑到也不可选，选中态保持不变。
      if (!(_choices[index] == _PlanChoice.trial && trialEnded)) {
        _selected = _choices[index];
      }
    });
  }

  void _tapChoice(int index) {
    _userInteracted = true;
    setState(() {
      _selected = _choices[index];
      _pageIndex = index;
    });
    _planController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  /// 输入激活码弹窗：支持粘贴，自动去空格转大写，
  /// 格式不对本地拦截；后台错误按错误码给明确提示，
  /// 异设备时提供“转移到本机”。
  Future<void> _showActivationCodeDialog(
      {String? initialCode, bool restore = false}) async {
    final result = await showDialog<ActivationResult>(
      context: context,
      builder: (dialogContext) =>
          _ActivationCodeDialog(initialCode: initialCode, restore: restore),
    );
    if (!mounted || result == null || !result.ok) return;
    final s = AppStrings.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(
            s.activationSuccess(s.formatFull(result.expiresAt!.toLocal()))),
      ));
    // 激活成功权益立即生效，关闭付费墙直接使用。
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(false);
    } else {
      widget.onReadOnlyEnter?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final entitlement = ref.watch(entitlementProvider);
    _syncInitialSelection(entitlement);
    final now = DateTime.now();
    final trialEnded = entitlement.trialEnded(now);
    final trialActive = entitlement.status == EntitlementStatus.trial;

    final String subtitle;
    if (entitlement.developerMode) {
      subtitle = s.developerModeOn;
    } else {
      subtitle = switch (entitlement.status) {
        EntitlementStatus.subscribed => entitlement.subscriptionExpiresAt ==
                null
            ? s.subscribedSubtitle
            : '${s.subscribedSubtitle}\n'
                '${s.subscriptionExpiresOn(s.formatFull(entitlement.subscriptionExpiresAt!.toLocal()))}',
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
                            // 远程维护公告 / 最低版本提示（有才显示，
                            // 不阻塞任何功能）。
                            if (entitlement.remoteConfig?.maintenanceNotice !=
                                null) ...[
                              const SizedBox(height: 10),
                              Text(
                                entitlement.remoteConfig!.maintenanceNotice!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                            if (entitlement.remoteConfig?.updateRequired ??
                                false) ...[
                              const SizedBox(height: 10),
                              Text(
                                s.updateRequired(
                                    entitlement.remoteConfig!.minVersion!),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            // 三张方形方案卡：横向并列、左右滑动切换。
                            _PlanPager(
                              controller: _planController,
                              selected: _selected,
                              trialEnded: trialEnded,
                              trialActive: trialActive,
                              trialDaysLeft: entitlement.trialDaysLeft(now),
                              afdianEnabled: widget.afdianEnabled,
                              // 爱发电渠道显示爱发电定价（¥6/¥48），
                              // Play 渠道显示商店本地化价格/占位价。
                              // 远程配置价格优先，本地定价兜底；
                              // Play 渠道显示商店价/占位价。
                              yearlyPrice: s.pricePerYear(widget.afdianEnabled
                                  ? (entitlement.remoteConfig?.yearlyPrice ??
                                      SubscriptionChannelConfig
                                          .afdianYearlyPrice)
                                  : entitlement
                                      .priceOf(SubscriptionPlan.yearly)),
                              monthlyPrice: s.pricePerMonth(widget.afdianEnabled
                                  ? (entitlement.remoteConfig?.monthlyPrice ??
                                      SubscriptionChannelConfig
                                          .afdianMonthlyPrice)
                                  : entitlement
                                      .priceOf(SubscriptionPlan.monthly)),
                              onPageChanged: (index) =>
                                  _onPageChanged(index, trialEnded: trialEnded),
                              onTapChoice: _tapChoice,
                            ),
                            const SizedBox(height: 10),
                            _PlanDots(selectedIndex: _pageIndex),
                            const SizedBox(height: 18),
                            // 权益清单精简为核心三条，列在卡片下方。
                            _FeatureRow(text: s.paywallFeatureWrite),
                            _FeatureRow(text: s.paywallFeatureMood),
                            _FeatureRow(
                                text: s.paywallFeatureLocal, last: true),
                            const SizedBox(height: 22),
                            // 底部确认按钮（正常大小）：文字随选中卡
                            // 变化——试用卡“开始 7 天免费试用”，
                            // 月付/年付爱发电渠道“去爱发电购买”、Play“确认订阅”。
                            SizedBox(
                              height: 52,
                              child: FilledButton(
                                onPressed: _busy ? null : _confirm,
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
                                    : Text(_selected == _PlanChoice.trial
                                        ? s.startTrial
                                        : widget.afdianEnabled
                                            ? s.buyOnAfdian
                                            : s.confirmSubscribe),
                              ),
                            ),
                            const SizedBox(height: 16),
                            // 次级入口卡：输入激活码与恢复订阅是两件
                            // 不同的事，分两行写清——前者已有兑换码
                            // 直接开通，后者换机恢复已购/已激活权益。
                            // 不再另设“去爱发电购买”按钮，确认按钮
                            // 已直接跳爱发电。Play 渠道只留恢复行。
                            _SecondaryEntries(
                              afdianEnabled: widget.afdianEnabled,
                              busy: _busy,
                              onEnterCode: _showActivationCodeDialog,
                              onRestore: _restore,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              widget.afdianEnabled
                                  ? s.subscriptionTermsAfdian
                                  : s.subscriptionTerms,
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

/// 输入激活码弹窗。成功后以 ActivationResult 关闭弹窗，
/// 由付费墙提示到期日并关闭；失败留在弹窗内显示原因。
class _ActivationCodeDialog extends ConsumerStatefulWidget {
  const _ActivationCodeDialog({this.initialCode, this.restore = false});

  final String? initialCode;

  /// 恢复模式：主按钮走恢复/转移（原码或订单号），
  /// 标题与说明与新码激活区分开。
  final bool restore;

  @override
  ConsumerState<_ActivationCodeDialog> createState() =>
      _ActivationCodeDialogState();
}

class _ActivationCodeDialogState extends ConsumerState<_ActivationCodeDialog> {
  late final _controller =
      TextEditingController(text: widget.initialCode ?? '');
  bool _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _errorMessage(AppStrings s, ActivationError? error) => switch (error) {
        ActivationError.codeNotFound => s.codeNotFound,
        ActivationError.codeUsedOtherDevice => s.codeUsedOtherDevice,
        ActivationError.codeRevoked => s.codeRevoked,
        ActivationError.rateLimited => s.codeRateLimited,
        ActivationError.invalidRequest => s.codeInvalidFormat,
        ActivationError.network => s.codeNetworkError,
        _ => s.codeUnknownError,
      };

  String _formatMessage(AppStrings s, ActivationCodeFormatError error) =>
      switch (error) {
        ActivationCodeFormatError.empty => s.codeEmpty,
        ActivationCodeFormatError.tooShort => s.codeTooShort,
        ActivationCodeFormatError.tooLong => s.codeTooLong,
        ActivationCodeFormatError.invalidCharacters => s.codeInvalidChars,
      };

  Future<void> _submit({required bool transfer}) async {
    final s = AppStrings.of(context);
    final code = normalizeActivationCode(_controller.text);
    final formatError = validateActivationCode(code);
    // 恢复入口容错：不符合码格式的长输入按订单号发送，
    // 不在本地拦截（服务层同样处理）。
    final asOrderNo =
        transfer && formatError != null && _controller.text.trim().length >= 6;
    if (formatError != null && !asOrderNo) {
      setState(() => _errorText = _formatMessage(s, formatError));
      return;
    }
    setState(() {
      _busy = true;
      _errorText = null;
    });
    final notifier = ref.read(entitlementProvider.notifier);
    // 传原文，服务层统一规范化/订单号判断。
    final result = transfer
        ? await notifier.restoreWithCode(_controller.text)
        : await notifier.activateWithCode(_controller.text);
    if (!mounted) return;
    if (result.ok) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {
      _busy = false;
      _errorText = _errorMessage(s, result.error);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(widget.restore ? s.restorePurchase : s.enterActivationCode),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            // 粘贴/输入时自动去空格转大写，所见即所发。
            inputFormatters: [
              TextInputFormatter.withFunction((oldValue, newValue) {
                final text = normalizeActivationCode(newValue.text);
                return TextEditingValue(
                  text: text,
                  selection: TextSelection.collapsed(offset: text.length),
                );
              }),
            ],
            decoration: InputDecoration(
              hintText: s.activationCodeHint,
              errorText: _errorText,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) {
              if (!_busy) _submit(transfer: widget.restore);
            },
          ),
          const SizedBox(height: 12),
          // 恢复入口常驻：卸载重装/换机/清数据后靠激活码
          // 或订单号恢复，异设备时转移到本机。
          Text(
            s.activationCodeHelp,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _submit(transfer: !widget.restore),
            child: Text(widget.restore ? s.activateCode : s.restoreOrTransfer),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed:
              _busy ? null : () => _submit(transfer: widget.restore),
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.restore ? s.restoreOrTransfer : s.activateCode),
        ),
      ],
    );
  }
}


/// 订阅页底部次级入口卡：实色卡片、统一行高，
/// 每行图标盒 + 标题 + 一句副标题 + 箭头。
class _SecondaryEntries extends StatelessWidget {
  const _SecondaryEntries({
    required this.afdianEnabled,
    required this.busy,
    required this.onEnterCode,
    required this.onRestore,
  });

  final bool afdianEnabled;
  final bool busy;
  final VoidCallback onEnterCode;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          border: Border.all(
            color: isDark
                ? Colors.white.withOpacity(0.10)
                : Colors.black.withOpacity(0.06),
          ),
        ),
        child: Column(
          children: [
            if (afdianEnabled) ...[
              _entry(
                context,
                icon: Icons.key_outlined,
                title: s.enterActivationCode,
                subtitle: s.enterCodeSubtitle,
                onTap: busy ? null : onEnterCode,
              ),
              const Divider(indent: 68, height: 1),
            ],
            _entry(
              context,
              icon: Icons.restore_outlined,
              title: s.restorePurchase,
              subtitle:
                  afdianEnabled ? s.restoreSubtitleAfdian : s.restoreSubtitlePlay,
              onTap: busy ? null : onRestore,
            ),
          ],
        ),
      ),
    );
  }

  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: primary.withOpacity(
                    theme.brightness == Brightness.dark ? 0.22 : 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 21, color: primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right,
                size: 20, color: theme.textTheme.bodySmall?.color),
          ],
        ),
      ),
    );
  }
}

/// 三张方形方案卡横向分页：试用 / 月付 / 年付，
/// 相邻卡露出大半，左右滑动切换选中。
class _PlanPager extends StatelessWidget {
  const _PlanPager({
    required this.controller,
    required this.selected,
    required this.trialEnded,
    required this.trialActive,
    required this.trialDaysLeft,
    required this.afdianEnabled,
    required this.yearlyPrice,
    required this.monthlyPrice,
    required this.onPageChanged,
    required this.onTapChoice,
  });

  final PageController controller;
  final _PlanChoice selected;
  final bool trialEnded;
  final bool trialActive;
  final int trialDaysLeft;
  final bool afdianEnabled;
  final String yearlyPrice;
  final String monthlyPrice;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onTapChoice;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 卡片为正方形：边长 = 分页宽度（viewportFraction 0.54）
        // 减去卡片左右各 6 的间距，相邻卡露出大半暗示可滑动。
        final cardSide = constraints.maxWidth * 0.54 - 12;
        return SizedBox(
          height: cardSide,
          child: PageView(
            controller: controller,
            // 相邻卡提前构建，滑动时不闪烁。
            allowImplicitScrolling: true,
            onPageChanged: onPageChanged,
            children: [
              _PlanCard(
                title: s.planTrial,
                price: s.trialFreePrice,
                note: trialActive
                    ? s.trialDaysLeft(trialDaysLeft)
                    : s.trialCardNote,
                badge: trialEnded ? s.trialEndedBadge : null,
                selected: selected == _PlanChoice.trial,
                // 试用已结束：变灰不可选。
                enabled: !trialEnded,
                onTap: () => onTapChoice(0),
              ),
              _PlanCard(
                title: s.planMonthly,
                price: monthlyPrice,
                note: afdianEnabled
                    ? s.planMonthlyNoteAfdian
                    : s.planMonthlyNotePlay,
                selected: selected == _PlanChoice.monthly,
                onTap: () => onTapChoice(1),
              ),
              _PlanCard(
                title: s.planYearly,
                price: yearlyPrice,
                note: afdianEnabled
                    ? s.planYearlyNoteAfdian
                    : s.planYearlyNotePlay,
                badge: s.yearlyBadge,
                selected: selected == _PlanChoice.yearly,
                onTap: () => onTapChoice(2),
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
        for (var i = 0; i < 3; i++)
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
/// 未选中实色卡片细边框；年付带“更划算”徽标；
/// 试用已结束时整卡变灰、不可点。
class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.note,
    required this.selected,
    required this.onTap,
    this.badge,
    this.enabled = true,
  });

  final String title;
  final String price;
  final String note;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;
  final bool enabled;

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
    final card = Material(
      color: selected && enabled ? selectedSurface : surface,
      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            border: Border.all(
              color: selected && enabled
                  ? primary
                  : (isDark
                      ? Colors.white.withOpacity(0.10)
                      : Colors.black.withOpacity(0.08)),
              width: selected && enabled ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    selected && enabled
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 22,
                    color: selected && enabled
                        ? primary
                        : theme.textTheme.bodySmall?.color,
                  ),
                ],
              ),
              if (badge != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: enabled
                        ? primary.withOpacity(isDark ? 0.24 : 0.12)
                        : theme.textTheme.bodySmall?.color?.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badge!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color:
                          enabled ? primary : theme.textTheme.bodySmall?.color,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                price,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.25,
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: AspectRatio(
        aspectRatio: 1,
        child: enabled ? card : Opacity(opacity: 0.45, child: card),
      ),
    );
  }
}
