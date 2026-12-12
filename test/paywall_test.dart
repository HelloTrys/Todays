import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/subscription/paywall_page.dart';

class _FakeSettings implements SettingsRepository {
  _FakeSettings([Map<String, String>? seed]) : store = {...?seed};
  final Map<String, String> store;
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}

class _UnavailableStore implements SubscriptionStore {
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<List<StoreProduct>> queryProducts() async => const [];
  @override
  Stream<List<StorePurchase>> get purchaseStream =>
      const Stream<List<StorePurchase>>.empty();
  @override
  Future<bool> buy(StoreProduct product) async => false;
  @override
  Future<void> restore() async {}
  @override
  Future<void> complete(StorePurchase purchase) async {}
}

/// 用固定权益状态搭付费墙：服务替身直接喂状态，不走商店。
Future<ProviderContainer> pumpPaywall(
  WidgetTester tester, {
  required Map<String, String> seed,
  bool gate = false,
  bool activateTrial = true,
  VoidCallback? onReadOnlyEnter,
  Locale locale = const Locale('zh', 'CN'),
}) async {
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final settings = _FakeSettings(seed);
  final service = EntitlementService(
    settings: settings,
    store: _UnavailableStore(),
  );
  final container = ProviderContainer(overrides: [
    settingsRepositoryProvider.overrideWithValue(settings),
    entitlementServiceProvider.overrideWithValue(service),
  ]);
  addTearDown(container.dispose);
  await container.read(entitlementProvider.notifier).initialize();
  if (activateTrial) {
    await container.read(entitlementProvider.notifier).activateTrial();
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
        home: PaywallPage(gate: gate, onReadOnlyEnter: onReadOnlyEnter),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('付费墙：试用状态、占位价、两档可选、恢复入口', (tester) async {
    await pumpPaywall(tester, seed: {});
    expect(find.text('继续记录你的每一天'), findsOneWidget);
    expect(find.textContaining('免费试用还剩'), findsOneWidget);
    // 商店不可用时显示占位价。
    expect(find.text('\$29.99 / 年'), findsOneWidget);
    expect(find.text('\$4.99 / 月'), findsOneWidget);
    expect(find.text('确认购买'), findsOneWidget);
    expect(find.text('恢复订阅'), findsOneWidget);
    expect(find.text('继续使用'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.textContaining('自动续费'), findsOneWidget);
    // 方形卡片并列，向左滑动切换到月付选中。
    final yearlyCard = find.ancestor(
      of: find.text('年付'),
      matching: find.byType(AspectRatio),
    );
    final cardSize = tester.getSize(yearlyCard.first);
    expect(cardSize.width, closeTo(cardSize.height, 0.1));
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.text('月付'), findsOneWidget);
  });

  testWidgets('付费墙英文文案', (tester) async {
    await pumpPaywall(tester, seed: {}, locale: const Locale('en', 'US'));
    expect(find.text('Keep recording every day'), findsOneWidget);
    expect(find.text('\$29.99 / year'), findsOneWidget);
    expect(find.text('Restore subscription'), findsOneWidget);
    expect(find.text('Confirm purchase'), findsOneWidget);
  });

  testWidgets('过期拦截页：右上角叉只读进入，无继续使用按钮', (tester) async {
    final longAgo = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch
        .toString();
    var entered = false;
    final container = await pumpPaywall(
      tester,
      seed: {SettingKeys.subTrialStartMs: longAgo},
      gate: true,
      onReadOnlyEnter: () => entered = true,
    );
    expect(container.read(entitlementProvider).isReadOnly, isTrue);
    expect(find.textContaining('免费试用已结束'), findsOneWidget);
    expect(find.text('继续使用'), findsNothing);
    expect(find.text('只读进入'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(entered, isTrue);
  });

  testWidgets('手动激活试用：打开付费墙不倒计时，点击确认才开始', (tester) async {
    final container = await pumpPaywall(
      tester,
      seed: {},
      activateTrial: false,
    );
    expect(container.read(entitlementProvider).status,
        EntitlementStatus.notStarted);
    expect(container.read(entitlementProvider).canWrite, isFalse);
    expect(find.textContaining('试用尚未开始'), findsOneWidget);
    expect(find.text('手动激活 7 天免费试用'), findsOneWidget);
    expect(find.text('直接订阅'), findsOneWidget);
    expect(find.text('恢复订阅'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.tap(find.text('手动激活 7 天免费试用'));
    await tester.pumpAndSettle();
    expect(container.read(entitlementProvider).status, EntitlementStatus.trial);
    expect(container.read(entitlementProvider).canWrite, isTrue);
    expect(find.textContaining('免费试用还剩 7 天'), findsOneWidget);
    expect(find.text('确认购买'), findsOneWidget);
  });

  testWidgets('只读守卫：过期时 guardWrite 弹付费墙并拦截，试用中放行', (tester) async {
    final longAgo = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch
        .toString();
    final settings = _FakeSettings({SettingKeys.subTrialStartMs: longAgo});
    final service = EntitlementService(
      settings: settings,
      store: _UnavailableStore(),
    );
    final container = ProviderContainer(overrides: [
      settingsRepositoryProvider.overrideWithValue(settings),
      entitlementServiceProvider.overrideWithValue(service),
    ]);
    addTearDown(container.dispose);
    await container.read(entitlementProvider.notifier).initialize();
    await container.read(entitlementProvider.notifier).refresh();
    expect(container.read(entitlementProvider).isReadOnly, isTrue);

    bool? guardResult;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('zh', 'CN'),
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    guardResult = await guardWrite(context);
                  },
                  child: const Text('写日记'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('写日记'));
    await tester.pumpAndSettle();
    // 付费墙弹出来了，守卫还没放行。
    expect(find.text('继续记录你的每一天'), findsOneWidget);
    expect(guardResult, isNull);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(guardResult, isFalse);

    // 开开发者模式后守卫直接放行，不再弹付费墙。
    await container.read(entitlementProvider.notifier).toggleDeveloperMode();
    await tester.tap(find.text('写日记'));
    await tester.pumpAndSettle();
    expect(guardResult, isTrue);
    expect(find.text('继续记录你的每一天'), findsNothing);
  });
}
