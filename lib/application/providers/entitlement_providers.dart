import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';

/// 权益服务单例（测试可覆盖为替身商店）。
final entitlementServiceProvider = Provider<EntitlementService>((ref) {
  final service = EntitlementService(
    settings: ref.watch(settingsRepositoryProvider),
    store: PlayBillingStore(),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// 当前权益状态：所有功能入口通过它判断能否写入。
final entitlementProvider =
    StateNotifierProvider<EntitlementNotifier, EntitlementState>(
        (ref) => EntitlementNotifier(ref));

class EntitlementNotifier extends StateNotifier<EntitlementState> {
  EntitlementNotifier(this._ref) : super(const EntitlementState()) {
    final service = _ref.read(entitlementServiceProvider);
    _sub = service.stateStream.listen((s) {
      if (mounted) state = s;
    });
  }

  final Ref _ref;
  late final StreamSubscription<EntitlementState> _sub;
  bool _initStarted = false;

  EntitlementService get _service => _ref.read(entitlementServiceProvider);

  /// 订阅提示流（购买成功/取消/失败/恢复结果），付费墙监听弹提示。
  Stream<SubscriptionNotice> get notices => _service.notices;

  /// 启动初始化（RootGate 调用，只跑一次）。
  Future<void> initialize() async {
    if (_initStarted) return;
    _initStarted = true;
    state = await _service.initialize();
  }

  /// 引导完成后开始 7 天试用（已开始过只刷新状态）。
  Future<void> ensureTrialStarted() async {
    state = await _service.ensureTrialStarted();
  }

  Future<bool> buy(SubscriptionPlan plan) => _service.buy(plan);

  Future<void> restore() => _service.restore();

  Future<bool> toggleDeveloperMode() async {
    final on = await _service.toggleDeveloperMode();
    state = _service.state;
    return on;
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
