import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/presentation/lock/lock_page.dart';

/// 内存版设置仓储：锁屏测试用。
class _FakeSettingsRepository implements SettingsRepository {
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

Future<void> _pumpLock(
  WidgetTester tester,
  AppLockService service,
  VoidCallback onUnlocked,
) async {
  // 锁屏按手机竖屏设计：测试视口设为 360×800 逻辑像素，
  // 避免默认 800×600 下“解锁”按钮落到可视区外。
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: LockPage(service: service, onUnlocked: onUnlocked),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _enterPin(WidgetTester tester, String pin) async {
  for (final ch in pin.split('')) {
    await tester.tap(find.text(ch).first);
    await tester.pump();
  }
}

void main() {
  testWidgets('锁屏：输对 PIN 解锁', (tester) async {
    final repo = _FakeSettingsRepository();
    final service = AppLockService(repo);
    await service.setPin('1234');
    var unlocked = false;
    await _pumpLock(tester, service, () => unlocked = true);

    await _enterPin(tester, '1234');
    await tester.tap(find.text('解锁'));
    await tester.pumpAndSettle();
    expect(unlocked, isTrue);
  });

  testWidgets('锁屏：输错 PIN 提示错误且不解锁', (tester) async {
    final repo = _FakeSettingsRepository();
    final service = AppLockService(repo);
    await service.setPin('1234');
    var unlocked = false;
    await _pumpLock(tester, service, () => unlocked = true);

    await _enterPin(tester, '9999');
    await tester.tap(find.text('解锁'));
    await tester.pumpAndSettle();
    expect(unlocked, isFalse);
    expect(find.text('密码不对，请重试'), findsOneWidget);
  });

  testWidgets('锁屏：6 位 PIN 输满自动提交', (tester) async {
    final repo = _FakeSettingsRepository();
    final service = AppLockService(repo);
    await service.setPin('123456');
    var unlocked = false;
    await _pumpLock(tester, service, () => unlocked = true);

    await _enterPin(tester, '123456');
    await tester.pumpAndSettle();
    expect(unlocked, isTrue);
  });
}
