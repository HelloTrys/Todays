import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/subscription/activation.dart';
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

/// 激活码接口替身：记录调用，结果由测试预置，不真联网。
class _FakeActivationApi implements ActivationApi {
  ActivationResult activateResult = ActivationResult.success(
    token: 'token-1',
    plan: SubscriptionPlan.yearly,
    expiresAt: DateTime(2027, 12, 12),
  );
  ActivationResult restoreResult = ActivationResult.success(
    token: 'token-2',
    plan: SubscriptionPlan.yearly,
    expiresAt: DateTime(2027, 12, 12),
  );
  final List<String> activatedCodes = [];
  final List<String> restoredCodes = [];
  int statusCalls = 0;
  RemoteConfig? config;

  @override
  Future<ActivationResult> activate(String code, String deviceId) async {
    activatedCodes.add(code);
    return activateResult;
  }

  @override
  Future<ActivationResult> restore(String code, String deviceId,
      {bool isOrderNo = false}) async {
    restoredCodes.add(code);
    return restoreResult;
  }

  @override
  Future<RemoteConfig?> fetchConfig() async => config;

  @override
  Future<ActivationStatusResult> status(String deviceId, String token) async {
    statusCalls++;
    return const ActivationStatusResult.failure(ActivationError.network);
  }
}

/// 用固定权益状态搭付费墙：服务替身直接喂状态，不走商店。
Future<ProviderContainer> pumpPaywall(
  WidgetTester tester, {
  required Map<String, String> seed,
  bool gate = false,
  bool activateTrial = true,
  VoidCallback? onReadOnlyEnter,
  Locale locale = const Locale('zh', 'CN'),
  ActivationApi? activationApi,
  bool afdianEnabled = true,
  Future<bool> Function(Uri uri)? openExternalUrl,
  String? initialActivationCode,
}) async {
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final settings = _FakeSettings(seed);
  final service = EntitlementService(
    settings: settings,
    store: _UnavailableStore(),
    activationApi: activationApi ?? _FakeActivationApi(),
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
        home: PaywallPage(
          gate: gate,
          onReadOnlyEnter: onReadOnlyEnter,
          afdianEnabled: afdianEnabled,
          openExternalUrl: openExternalUrl,
          initialActivationCode: initialActivationCode,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('订阅页三卡：试用/月付/年付滑动、默认年付、动态按钮、次级入口', (tester) async {
    final opened = <Uri>[];
    await pumpPaywall(
      tester,
      seed: {},
      openExternalUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    expect(find.text('继续记录你的每一天'), findsOneWidget);
    expect(find.textContaining('免费试用还剩'), findsWidgets);
    // 爱发电渠道显示爱发电定价，年付带更划算。
    expect(find.text('¥60 / 年'), findsOneWidget);
    expect(find.text('¥6 / 月'), findsOneWidget);
    expect(find.text('更划算'), findsOneWidget);
    // 爱发电渠道文案：付款方式与到期手动续费写清。
    expect(find.textContaining('爱发电付款，到期手动续费'), findsWidgets);
    expect(find.textContaining('不会自动扣款'), findsOneWidget);
    // 默认选中年付，确认按钮直接去爱发电购买（无独立购买按钮）；
    // 恢复订阅与输入激活码是底部次级入口两行，副标题区分。
    expect(find.text('去爱发电购买'), findsOneWidget);
    expect(find.text('确认订阅'), findsNothing);
    expect(find.text('已有兑换码，在此开通'), findsOneWidget);
    expect(find.text('换手机后，恢复已激活的权益'), findsOneWidget);
    expect(find.text('恢复订阅'), findsOneWidget);
    expect(find.text('继续使用'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('输入激活码'), findsOneWidget);
    expect(find.text('去爱发电购买激活码'), findsNothing);
    // 方形卡片。
    final yearlyCard = find.ancestor(
      of: find.text('年付'),
      matching: find.byType(AspectRatio),
    );
    final cardSize = tester.getSize(yearlyCard.first);
    expect(cardSize.width, closeTo(cardSize.height, 0.1));
    // 向右滑到月付，再滑到试用卡，按钮文案随选中卡变化。
    await tester.drag(find.byType(PageView), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(find.text('月付'), findsOneWidget);
    expect(find.text('去爱发电购买'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(find.text('7 天免费试用'), findsOneWidget);
    expect(find.text('免费'), findsOneWidget);
    expect(find.text('开始 7 天免费试用'), findsOneWidget);
    // 滑回年付点确认按钮打开爱发电链接（占位常量）。
    await tester.drag(find.byType(PageView), const Offset(-160, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(-160, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('去爱发电购买'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(SubscriptionChannelConfig.afdianPurchaseUrl)]);
  });

  testWidgets('订阅页英文文案', (tester) async {
    await pumpPaywall(tester, seed: {}, locale: const Locale('en', 'US'));
    expect(find.text('Keep recording every day'), findsOneWidget);
    expect(find.text('¥60 / year'), findsOneWidget);
    expect(find.text('Restore subscription'), findsOneWidget);
    expect(find.text('Buy on Afdian'), findsOneWidget);
    expect(find.text('Enter activation code'), findsOneWidget);
    expect(find.text('Have a code? Activate it here'), findsOneWidget);
  });

  testWidgets('Play 渠道：爱发电入口隐藏，谷歌订阅文案', (tester) async {
    await pumpPaywall(tester, seed: {}, afdianEnabled: false);
    expect(find.text('输入激活码'), findsNothing);
    expect(find.text('去爱发电购买'), findsNothing);
    expect(find.text('换手机后，恢复已购订阅'), findsOneWidget);
    expect(find.textContaining('谷歌订阅，自动续费'), findsWidgets);
    // Play 渠道商店不可用时显示占位价。
    expect(find.text('\$29.99 / 年'), findsOneWidget);
    expect(find.textContaining('Google Play 扣款并自动续费'), findsOneWidget);
    expect(find.text('确认订阅'), findsOneWidget);
    expect(find.text('恢复订阅'), findsOneWidget);
  });

  testWidgets('过期拦截页：试用卡变灰不可选标注已结束，右上角叉只读进入', (tester) async {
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
    // 默认选中年付；滑到试用卡：变灰、标注试用已结束、不可选，
    // 按钮保持去爱发电购买。
    expect(find.text('去爱发电购买'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(160, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(find.text('试用已结束'), findsOneWidget);
    final trialCard = find.ancestor(
      of: find.text('7 天免费试用'),
      matching: find.byType(Opacity),
    );
    expect(trialCard, findsWidgets);
    expect(tester.widget<Opacity>(trialCard.first).opacity, lessThan(1));
    await tester.tap(find.text('7 天免费试用'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('开始 7 天免费试用'), findsNothing);
    expect(find.text('去爱发电购买'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(entered, isTrue);
  });

  testWidgets('手动激活试用：未激活默认选中试用卡，点击确认才开始计时', (tester) async {
    final container = await pumpPaywall(
      tester,
      seed: {},
      activateTrial: false,
    );
    expect(container.read(entitlementProvider).status,
        EntitlementStatus.notStarted);
    expect(container.read(entitlementProvider).canWrite, isFalse);
    expect(find.textContaining('试用尚未开始'), findsOneWidget);
    // 默认选中试用卡，按钮是开始试用；试用卡写清免费/无需付款。
    expect(find.text('7 天免费试用'), findsOneWidget);
    expect(find.textContaining('无需付款，手动激活当天开始计时'), findsWidgets);
    expect(find.text('开始 7 天免费试用'), findsOneWidget);
    expect(find.text('恢复订阅'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.tap(find.text('开始 7 天免费试用'));
    await tester.pumpAndSettle();
    expect(container.read(entitlementProvider).status, EntitlementStatus.trial);
    expect(container.read(entitlementProvider).canWrite, isTrue);
    expect(find.textContaining('免费试用还剩 7 天'), findsWidgets);
    expect(find.text('去爱发电购买'), findsOneWidget);
  });

  testWidgets('输入激活码：格式校验、错误提示、异设备转移、成功显示到期日', (tester) async {
    final api = _FakeActivationApi()
      ..activateResult =
          const ActivationResult.failure(ActivationError.codeNotFound);
    final longAgo = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch
        .toString();
    final container = await pumpPaywall(
      tester,
      seed: {SettingKeys.subTrialStartMs: longAgo},
      activationApi: api,
    );
    expect(container.read(entitlementProvider).canWrite, isFalse);

    await tester.tap(find.text('输入激活码'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    // 格式不对：本地拦截，不发请求。
    await tester.enterText(find.byType(TextField), 'ab!');
    await tester.tap(find.text('激活'));
    await tester.pumpAndSettle();
    expect(find.textContaining('只能是字母和数字'), findsOneWidget);
    expect(api.activatedCodes, isEmpty);
    // 粘贴小写带空格：自动去空格转大写；码不存在给明确提示。
    await tester.enterText(find.byType(TextField), ' abcd-1234 ');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'ABCD1234');
    await tester.tap(find.text('激活'));
    await tester.pumpAndSettle();
    expect(api.activatedCodes, ['ABCD1234']);
    expect(find.textContaining('激活码不存在'), findsOneWidget);
    // 异设备：提示并提供转移到本机。
    api.activateResult =
        const ActivationResult.failure(ActivationError.codeUsedOtherDevice);
    await tester.tap(find.text('激活'));
    await tester.pumpAndSettle();
    expect(find.textContaining('原设备将失效'), findsOneWidget);
    expect(find.text('恢复 / 转移到本机'), findsOneWidget);
    await tester.tap(find.text('恢复 / 转移到本机'));
    await tester.pumpAndSettle();
    expect(api.restoredCodes, ['ABCD1234']);
    // 转移成功：权益立即生效，提示到期日。
    expect(container.read(entitlementProvider).status,
        EntitlementStatus.subscribed);
    expect(container.read(entitlementProvider).canWrite, isTrue);
    expect(find.textContaining('激活成功'), findsOneWidget);
    expect(find.textContaining('2027年12月12日'), findsWidgets);
  });

  testWidgets('输入激活码英文错误提示', (tester) async {
    final api = _FakeActivationApi()
      ..activateResult =
          const ActivationResult.failure(ActivationError.rateLimited);
    await pumpPaywall(
      tester,
      seed: {},
      locale: const Locale('en', 'US'),
      activationApi: api,
    );
    await tester.tap(find.text('Enter activation code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'ABCD1234');
    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Too many attempts'), findsOneWidget);
  });

  testWidgets('远程配置：价格/公告/升级提示以远程为准', (tester) async {
    final api = _FakeActivationApi()
      ..config = const RemoteConfig(
        monthlyPrice: '¥8',
        yearlyPrice: '¥60',
        maintenanceNotice: '今晚维护',
        minVersion: '9.9.9',
      );
    await pumpPaywall(tester, seed: {}, activationApi: api);
    await tester.pumpAndSettle();
    expect(find.text('¥60 / 年'), findsOneWidget);
    expect(find.text('今晚维护'), findsOneWidget);
    expect(find.textContaining('请升级到 9.9.9'), findsOneWidget);
  });

  testWidgets('深链预填：打开订阅页自动弹出激活码输入框并预填', (tester) async {
    await pumpPaywall(
      tester,
      seed: {},
      initialActivationCode: parseActivationDeepLink(
          Uri.parse('todays://activate?code=abcd-1234')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'ABCD1234');
    expect(find.textContaining('卸载重装'), findsOneWidget);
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
