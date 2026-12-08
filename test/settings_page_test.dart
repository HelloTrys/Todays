import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/domain/repositories/repositories.dart';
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

Future<void> pumpSettings(
    WidgetTester tester, FakeSettingsRepository repo) async {
  // 注册真机通知插件的 method-channel 实现，并用 mock 顶住平台通道，
  // 让提醒流程（initialize → zonedSchedule → cancel）能完整跑完。
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('dexterous.com/flutter/local_notifications'),
    (MethodCall call) async {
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
  // 加高测试视口，让整个设置页一次可见，避免 ListView 懒加载
  // 与透明 AppBar 遮挡点击的测试干扰。
  tester.view.physicalSize = const Size(800, 2600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repo),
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
  testWidgets('主题：点整行弹出底部选项单，选深色立即生效', (tester) async {
    final repo = FakeSettingsRepository();
    await pumpSettings(tester, repo);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsPage)));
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
    final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsPage)));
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
    expect(tester.takeException(), isNull,
        reason: '打开提醒不应抛未处理异常（时区未初始化等）');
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

  testWidgets('应用锁开关：打开后弹出 PIN 设置并能保存', (tester) async {
    final repo = FakeSettingsRepository();
    await pumpSettings(tester, repo);
    final sw = switchInRow('应用锁');
    expect(sw, findsOneWidget);
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(find.text('设置应用密码'), findsOneWidget,
        reason: '点开应用锁开关应弹出 PIN 设置对话框');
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
