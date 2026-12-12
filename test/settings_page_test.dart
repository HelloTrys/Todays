import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/presentation/settings/settings_page.dart';

/// 内存版设置仓储：复现设置页交互用。
class FakeSettingsRepository implements SettingsRepository {
  final Map<String, String> store = {};
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async {
    store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    store.remove(key);
  }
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

Future<void> pumpSettings(
  WidgetTester tester,
  FakeSettingsRepository repo, {
  Map<String, bool>? reminderPermissionStatus,
  List<String>? systemSettingsCalls,
  List<MethodCall>? notificationCalls,
}) async {
  final permissionStatus = reminderPermissionStatus ??
      <String, bool>{
        'exactAlarmsGranted': false,
        'batteryOptimizationIgnored': false,
      };
  // 注册真机通知插件的 method-channel 实现，并用 mock 顶住平台通道，
  // 让提醒流程（initialize → zonedSchedule → cancel）能完整跑完。
  ReminderService.resetForTesting();
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (MethodCall call) async {
      notificationCalls?.add(call);
      switch (call.method) {
        // 原生 initialize 返回 bool，mock 必须返回 bool 而不是 null，
        // 否则插件侧报类型错，init 直接失败。
        case 'initialize':
        case 'requestNotificationsPermission':
          return true;
        default:
          return null;
      }
    },
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('todays/app_settings'),
    (MethodCall call) async {
      if (call.method == 'getReminderPermissionStatus') {
        return permissionStatus;
      }
      systemSettingsCalls?.add(call.method);
      return true;
    },
  );
  // 加高测试视口，让整个设置页一次可见，避免 ListView 懒加载
  // 与透明 AppBar 遮挡点击的测试干扰。
  // 设置页写入入口受权益守卫：测试里手动激活试用，
  // 与真实用户确认激活后的状态一致。
  final entitlementService = EntitlementService(
    settings: repo,
    store: _UnavailableStore(),
  );
  await entitlementService.initialize();
  await entitlementService.activateTrial();
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repo),
        entitlementServiceProvider.overrideWithValue(entitlementService),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder switchInRow(String title) {
  final row = find.ancestor(
    of: find.text(title),
    matching: find.byType(InkWell),
  );
  return find.descendant(of: row, matching: find.byType(Switch));
}

void main() {
  testWidgets('分组标题与统一副标题：订阅/隐私，自定义通知紧跟提醒时间', (tester) async {
    final repo = FakeSettingsRepository();
    repo.store['reminder_enabled'] = 'true';
    repo.store['reminder_time'] = '20:00';
    await pumpSettings(tester, repo);

    // 分组小标题只改上面：订阅（行内仍是 Todays 订阅）、隐私；
    // 外观 / 记录不动。
    expect(find.text('订阅'), findsOneWidget);
    expect(find.text('Todays 订阅'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('记录'), findsOneWidget);
    expect(find.text('隐私'), findsOneWidget);
    expect(find.text('提醒与隐私'), findsNothing);

    // 每行都有简短介绍。
    for (final subtitle in [
      '选择浅色、深色或跟随系统',
      '选择界面显示语言',
      '设置日历每周的开始日',
      '按关键词和日期查找日记',
      '查看心情分布和年度变化',
      '写一封给未来自己的信',
      '选择每天收到提醒的时间',
      '写一段文字，立即或定时发通知',
      '打开 App 时需要密码或生物识别',
      '含日记、心情与标签，可分享保存',
      '选择 JSON 备份，重复内容自动跳过',
      '导入、启用、卸载 JavaScript 插件',
      '重新看一遍首次打开时的介绍',
      '通过邮件向我们反馈问题',
      '打开官网了解更多',
    ]) {
      expect(find.text(subtitle), findsOneWidget, reason: subtitle);
    }

    final timeY = tester.getTopLeft(find.text('提醒时间')).dy;
    final customY = tester.getTopLeft(find.text('自定义通知')).dy;
    final exactY = tester.getTopLeft(find.text('精确闹钟')).dy;
    expect(customY, greaterThan(timeY));
    expect(customY, lessThan(exactY));

    // 关于顺序：版本 → 联系我们 → 查看更多 → 新手引导；
    // 查看更多副标题不显示网址原文。
    final versionY = tester.getTopLeft(find.text('Todays')).dy;
    final contactY = tester.getTopLeft(find.text('联系我们')).dy;
    final moreY = tester.getTopLeft(find.text('查看更多')).dy;
    final guideY = tester.getTopLeft(find.text('查看新手引导')).dy;
    expect(contactY, greaterThan(versionY));
    expect(moreY, greaterThan(contactY));
    expect(guideY, greaterThan(moreY));
    expect(find.textContaining('projects.kusteo.com'), findsNothing);
  });

  testWidgets('主题：点整行弹出底部选项单，选深色立即生效', (tester) async {
    final repo = FakeSettingsRepository();
    await pumpSettings(tester, repo);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(SettingsPage)));
    await tester.tap(find.text('主题'));
    await tester.pumpAndSettle();
    // 底部选项单打开，有三个选项（行尾当前值 + 单内选项会重复出现）
    expect(find.text('跟随系统'), findsWidgets);
    expect(find.text('浅色'), findsOneWidget);
    expect(find.text('深色'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(repo.store['theme_mode'], 'dark');
    expect(tester.takeException(), isNull);
  });

  testWidgets('每周起始日：点整行弹出底部选项单，选周一生效', (tester) async {
    final repo = FakeSettingsRepository();
    await pumpSettings(tester, repo);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(SettingsPage)));
    await tester.tap(find.text('每周起始日'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('周一'));
    await tester.pumpAndSettle();
    expect(container.read(weekStartDayProvider), 1);
    expect(repo.store['week_start_day'], '1');
    expect(tester.takeException(), isNull);
  });

  testWidgets('每日提醒开关：打开后能保存并真的排程', (tester) async {
    final repo = FakeSettingsRepository();
    await pumpSettings(tester, repo);
    final sw = switchInRow('每日提醒');
    expect(sw, findsOneWidget);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '打开提醒不应抛未处理异常（时区未初始化等）');
    expect(repo.store['reminder_enabled'], 'true');
    // 开关应保持开启态（排程失败时不应假装开启）
    final widget = tester.widget<Switch>(sw);
    expect(widget.value, isTrue);
  });

  testWidgets('提醒时间：点开底部滚轮选择器，点确定保存', (tester) async {
    final repo = FakeSettingsRepository();
    repo.store['reminder_enabled'] = 'true';
    repo.store['reminder_time'] = '20:00';
    await pumpSettings(tester, repo);
    final timeRow = find.text('提醒时间');
    expect(timeRow, findsOneWidget);
    await tester.tap(timeRow);
    await tester.pumpAndSettle();
    // 底部滚轮选择器出现：时/分两列 + 取消/确定
    expect(find.text('提醒时间'), findsWidgets);
    expect(find.text('确定'), findsOneWidget);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.store['reminder_time'], '20:00');
    expect(repo.store['reminder_enabled'], 'true');
  });

  testWidgets('提醒可靠性状态：展示、去开启、回前台自动精确重排', (tester) async {
    final repo = FakeSettingsRepository();
    repo.store['reminder_enabled'] = 'true';
    repo.store['reminder_time'] = '20:00';
    final status = <String, bool>{
      'exactAlarmsGranted': false,
      'batteryOptimizationIgnored': false,
    };
    final systemSettingsCalls = <String>[];
    final notificationCalls = <MethodCall>[];
    await pumpSettings(
      tester,
      repo,
      reminderPermissionStatus: status,
      systemSettingsCalls: systemSettingsCalls,
      notificationCalls: notificationCalls,
    );

    expect(find.text('精确闹钟'), findsOneWidget);
    expect(find.text('未开启，提醒可能延迟'), findsOneWidget);
    expect(find.text('电池优化'), findsOneWidget);
    expect(find.text('未豁免，提醒可能延迟'), findsOneWidget);
    expect(find.text('去开启'), findsNWidgets(2));

    // 视觉规格：图标盒 44×44、行内按钮高 36、箭头 20、开关宽 52。
    for (final element in find.byType(IconBox).evaluate()) {
      expect(tester.getSize(find.byWidget(element.widget)), const Size(44, 44));
    }
    expect(tester.getSize(find.byType(OutlinedButton).first).height, 36);
    final chevron = tester.widget<Icon>(find.byIcon(Icons.chevron_right).first);
    expect(chevron.size, AppTheme.settingsChevronSize);
    expect(tester.getSize(find.byType(Switch).first).width, 52);

    await tester.tap(find.text('去开启').first);
    await tester.pumpAndSettle();
    expect(systemSettingsCalls, ['openExactAlarmSettings']);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    status['exactAlarmsGranted'] = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    for (var i = 0;
        i < 20 &&
            notificationCalls
                .where((call) => call.method == 'zonedSchedule')
                .isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('已开启，提醒准时到达'), findsOneWidget);
    expect(find.text('去开启'), findsOneWidget);
    expect(
      notificationCalls.where((call) => call.method == 'zonedSchedule'),
      isNotEmpty,
    );

    await tester.tap(find.text('去开启'));
    await tester.pumpAndSettle();
    expect(
      systemSettingsCalls,
      ['openExactAlarmSettings', 'openBatteryOptimizationSettings'],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('自定义通知：可立即发送，也可定时发送', (tester) async {
    final repo = FakeSettingsRepository();
    final notificationCalls = <MethodCall>[];
    await pumpSettings(tester, repo, notificationCalls: notificationCalls);

    expect(find.text('测试提醒'), findsNothing);
    await tester.tap(find.text('自定义通知'));
    await tester.pumpAndSettle();
    expect(find.text('标题（可选）'), findsOneWidget);
    expect(find.text('通知内容'), findsOneWidget);
    expect(find.text('立即发送'), findsOneWidget);
    expect(find.text('定时发送'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '喝水提醒');
    await tester.enterText(find.byType(TextField).last, '现在喝一杯水');
    await tester.tap(find.text('发送通知'));
    await tester.pumpAndSettle();
    var schedules = notificationCalls
        .where((call) => call.method == 'zonedSchedule')
        .toList();
    expect(schedules, hasLength(1));
    expect(schedules.single.arguments.toString(), contains('喝水提醒'));
    expect(schedules.single.arguments.toString(), contains('现在喝一杯水'));
    expect(find.text('自定义通知已安排，3 秒后留意通知'), findsOneWidget);

    await tester.tap(find.text('自定义通知'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '记得带钥匙');
    await tester.tap(find.text('定时发送'));
    await tester.pumpAndSettle();
    expect(find.text('通知时间'), findsOneWidget);
    await tester.tap(find.text('通知时间'));
    await tester.pumpAndSettle();
    expect(find.text('确定'), findsOneWidget);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送通知'));
    await tester.pumpAndSettle();
    schedules = notificationCalls
        .where((call) => call.method == 'zonedSchedule')
        .toList();
    expect(schedules, hasLength(2));
    expect(schedules.last.arguments.toString(), contains('记得带钥匙'));
    expect(find.textContaining('自定义通知已安排，将于'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('应用锁开关：打开后弹出 PIN 设置并能保存', (tester) async {
    final repo = FakeSettingsRepository();
    await pumpSettings(tester, repo);
    final sw = switchInRow('应用锁');
    expect(sw, findsOneWidget);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(find.text('设置应用密码'), findsOneWidget, reason: '点开应用锁开关应弹出 PIN 设置对话框');
    await tester.enterText(find.byType(TextField), '1234');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.store['app_lock_enabled'], 'true');
    final widget = tester.widget<Switch>(sw);
    expect(widget.value, isTrue);
  });

  testWidgets('应用锁整行可点：点标题也能弹出 PIN 设置', (tester) async {
    final repo = FakeSettingsRepository();
    await pumpSettings(tester, repo);
    await tester.tap(find.text('应用锁'));
    await tester.pumpAndSettle();
    expect(find.text('设置应用密码'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
