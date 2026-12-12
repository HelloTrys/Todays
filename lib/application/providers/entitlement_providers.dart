import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/infrastructure/subscription/activation.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';

/// 权益服务单例（测试可覆盖为替身商店/替身激活接口）。
final entitlementServiceProvider = Provider<EntitlementService>((ref) {
  final service = EntitlementService(
    settings: ref.watch(settingsRepositoryProvider),
    store: PlayBillingStore(),
    activationApi: HttpActivationApi(),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// 当前权益状态：所有功能入口通过它判断能否写入。
final entitlementProvider =
    StateNotifierProvider<EntitlementNotifier, EntitlementState>(
        (ref) => EntitlementNotifier(ref));

class EntitlementNotifier extends StateNotifier<EntitlementState> {
  EntitlementNotifier(this._ref)
      : super(_ref.read(entitlementServiceProvider).state) {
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

  /// 用户手动确认后激活 7 天试用（确认当天起算）。
  Future<void> activateTrial() async {
    state = await _service.activateTrial();
  }

  /// 重新计算权益状态（不激活试用）。
  Future<void> refresh() async {
    state = await _service.refresh();
  }

  Future<bool> buy(SubscriptionPlan plan) => _service.buy(plan);

  Future<void> restore() => _service.restore();

  /// 输入爱发电激活码激活，成功权益立即生效。
  Future<ActivationResult> activateWithCode(String code) async {
    final result = await _service.activateWithCode(code);
    state = _service.state;
    return result;
  }

  /// 把已在其他设备使用的激活码转移到本机。
  Future<ActivationResult> restoreWithCode(String code) async {
    final result = await _service.restoreWithCode(code);
    state = _service.state;
    return result;
  }

  /// 打开订阅页时节流向后台核对激活码状态。
  Future<void> refreshActivationStatus() async {
    await _service.refreshActivationStatus();
    state = _service.state;
  }

  /// 打开订阅页时节流拉取远程配置（失败用本地兜底）。
  Future<void> refreshRemoteConfig() async {
    await _service.refreshRemoteConfig();
    state = _service.state;
  }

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
