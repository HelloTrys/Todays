import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';

class _FakeSettings implements SettingsRepository {
  final Map<String, String> store = {};
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}

class _FakeStore implements SubscriptionStore {
  bool available = true;
  List<StoreProduct> products = const [];
  final controller = StreamController<List<StorePurchase>>.broadcast();
  final List<StorePurchase> completed = [];
  bool buyResult = true;
  int restoreCalls = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<List<StoreProduct>> queryProducts() async => products;

  @override
  Stream<List<StorePurchase>> get purchaseStream => controller.stream;

  @override
  Future<bool> buy(StoreProduct product) async => buyResult;

  @override
  Future<void> restore() async => restoreCalls++;

  @override
  Future<void> complete(StorePurchase purchase) async =>
      completed.add(purchase);
}

void main() {
  group('权益状态机与试用计时', () {
    test('未激活不自动倒计时 → 手动激活 → 7 天后只读', () async {
      final settings = _FakeSettings();
      var now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore()..available = false,
        clock: () => now,
      );
      final initial = await service.initialize();
      expect(initial.status, EntitlementStatus.notStarted);
      expect(initial.canWrite, isFalse); // 未激活只读浏览
      expect(initial.isReadOnly, isTrue);
      expect(settings.store[SettingKeys.subTrialStartMs], isNull);
      // 重新打开 / 刷新状态也不会自动开始倒计时。
      expect((await service.refresh()).status, EntitlementStatus.notStarted);
      expect(settings.store[SettingKeys.subTrialStartMs], isNull);

      final trial = await service.activateTrial();
      expect(trial.status, EntitlementStatus.trial);
      expect(trial.trialDaysLeft(now), 7);
      expect(trial.canWrite, isTrue);
      expect(settings.store[SettingKeys.subTrialStartMs], isNotNull);

      // 试用第 6 天：还剩 1 天多 → 显示 2 天（向上取整）。
      now = now.add(const Duration(days: 6));
      final day6 = await service.refresh();
      expect(day6.status, EntitlementStatus.trial);
      expect(day6.trialDaysLeft(now), 1);

      // 满 7 天：只读。
      now = DateTime(2026, 12, 19, 10, 0, 1);
      final expired = await service.refresh();
      expect(expired.status, EntitlementStatus.expiredReadOnly);
      expect(expired.canWrite, isFalse);
      expect(expired.isReadOnly, isTrue);
      service.dispose();
    });

    test('把系统时间往回调不能延长试用', () async {
      final settings = _FakeSettings();
      var now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore()..available = false,
        clock: () => now,
      );
      await service.initialize();
      await service.activateTrial();

      // 正常用到第 8 天（已过期），再把表调回第 1 天。
      now = DateTime(2026, 12, 20, 10);
      expect(
          (await service.refresh()).status, EntitlementStatus.expiredReadOnly);
      now = DateTime(2026, 12, 13, 10);
      final afterRewind = await service.refresh();
      expect(afterRewind.status, EntitlementStatus.expiredReadOnly);
      expect(afterRewind.canWrite, isFalse);
      service.dispose();
    });

    test('商店不可用时降级到本地试用，不崩且价格用占位价', () async {
      final service = EntitlementService(
        settings: _FakeSettings(),
        store: _FakeStore()..available = false,
        clock: () => DateTime(2026, 12, 12),
      );
      await service.initialize();
      await service.activateTrial();
      // 等后台商店刷新跑完。
      await Future<void>.delayed(Duration.zero);
      expect(service.state.storeAvailable, isFalse);
      expect(service.state.priceOf(SubscriptionPlan.monthly), '\$4.99');
      expect(service.state.priceOf(SubscriptionPlan.yearly), '\$29.99');

      final notices = <SubscriptionNotice>[];
      final sub = service.notices.listen(notices.add);
      final started = await service.buy(SubscriptionPlan.yearly);
      expect(started, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(notices, contains(SubscriptionNotice.storeUnavailable));
      await sub.cancel();
      service.dispose();
    });
  });

  group('订阅购买与恢复', () {
    test('购买成功 → 已订阅、确认购买、持久化到期', () async {
      final settings = _FakeSettings();
      final store = _FakeStore()
        ..products = const [
          StoreProduct(id: 'todays_pro_yearly', price: '\$29.99'),
        ];
      final now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: settings,
        store: store,
        clock: () => now,
      );
      await service.initialize();
      await service.activateTrial();
      await Future<void>.delayed(Duration.zero);
      expect(service.state.storeAvailable, isTrue);
      expect(service.state.priceOf(SubscriptionPlan.yearly), '\$29.99');

      store.controller.add([
        StorePurchase(
          productId: 'todays_pro_yearly',
          status: PurchaseStatus.purchased,
          purchaseId: 'order-1',
          transactionDate: now,
          pendingComplete: true,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(service.state.status, EntitlementStatus.subscribed);
      expect(service.state.plan, SubscriptionPlan.yearly);
      expect(service.state.canWrite, isTrue);
      expect(store.completed, hasLength(1));
      expect(settings.store[SettingKeys.subPlan], 'yearly');
      expect(settings.store[SettingKeys.subExpiryMs], isNotNull);

      // 重启后（新服务实例）离线也能判断已订阅。
      final relaunched = EntitlementService(
        settings: settings,
        store: _FakeStore()..available = false,
        clock: () => now.add(const Duration(days: 30)),
      );
      final state = await relaunched.initialize();
      expect(state.status, EntitlementStatus.subscribed);
      service.dispose();
      relaunched.dispose();
    });

    test('试用过期后恢复购买 → 恢复全部功能', () async {
      final settings = _FakeSettings();
      final store = _FakeStore();
      var now = DateTime(2026, 12, 1, 10);
      final service = EntitlementService(
        settings: settings,
        store: store,
        clock: () => now,
      );
      await service.initialize();
      await service.activateTrial();
      now = DateTime(2026, 12, 20, 10);
      expect((await service.refresh()).isReadOnly, isTrue);

      final notices = <SubscriptionNotice>[];
      final sub = service.notices.listen(notices.add);
      await service.restore();
      store.controller.add([
        StorePurchase(
          productId: 'todays_pro_monthly',
          status: PurchaseStatus.restored,
          purchaseId: 'order-2',
          transactionDate: now,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(service.state.status, EntitlementStatus.subscribed);
      expect(service.state.plan, SubscriptionPlan.monthly);
      expect(notices, contains(SubscriptionNotice.restoreDone));
      await sub.cancel();
      service.dispose();
    });

    test('购买取消/出错不改变权益，只给提示', () async {
      final store = _FakeStore();
      final service = EntitlementService(
        settings: _FakeSettings(),
        store: store,
        clock: () => DateTime(2026, 12, 12),
      );
      await service.initialize();
      await service.activateTrial();
      final notices = <SubscriptionNotice>[];
      final sub = service.notices.listen(notices.add);
      store.controller.add([
        const StorePurchase(
          productId: 'todays_pro_monthly',
          status: PurchaseStatus.canceled,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(service.state.status, EntitlementStatus.trial);
      expect(notices, contains(SubscriptionNotice.purchaseCancelled));
      await sub.cancel();
      service.dispose();
    });
  });

  group('开发者模式', () {
    test('过期只读时开启开发者模式 → 视为已订阅，再关恢复只读', () async {
      final settings = _FakeSettings();
      var now = DateTime(2026, 12, 1, 10);
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore()..available = false,
        clock: () => now,
      );
      await service.initialize();
      await service.activateTrial();
      now = DateTime(2026, 12, 20, 10);
      expect((await service.refresh()).isReadOnly, isTrue);

      expect(await service.toggleDeveloperMode(), isTrue);
      expect(service.state.developerMode, isTrue);
      expect(service.state.canWrite, isTrue);
      expect(settings.store[SettingKeys.subDeveloperMode], 'true');

      expect(await service.toggleDeveloperMode(), isFalse);
      expect(service.state.canWrite, isFalse);
      service.dispose();
    });
  });
}
