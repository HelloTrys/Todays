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
  // 锁屏按手机竖屏设计：测试视口设为 360×800 逻辑像素。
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

    // 无“解锁”按钮：输满 4 位自动验证。
    expect(find.text('解锁'), findsNothing);
    await _enterPin(tester, '1234');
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
    await tester.pumpAndSettle();
    expect(unlocked, isFalse);
    expect(find.text('密码不对，请重试'), findsOneWidget);
  });

  testWidgets('锁屏：圆点数量与密码位数一致（4 位 4 个、5 位 5 个）', (tester) async {
    for (final pin in ['1234', '12345']) {
      final repo = _FakeSettingsRepository();
      final service = AppLockService(repo);
      await service.setPin(pin);
      await _pumpLock(tester, service, () {});
      expect(
        find.byWidgetPredicate(
          (w) => w.key.toString().contains('pin-dot-'),
        ),
        findsNWidgets(pin.length),
      );
      // 卸掉上一棵树，避免 State 复用导致位数不重新读。
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('锁屏：5 位 PIN 输满自动验证', (tester) async {
    final repo = _FakeSettingsRepository();
    final service = AppLockService(repo);
    await service.setPin('12345');
    var unlocked = false;
    await _pumpLock(tester, service, () => unlocked = true);

    await _enterPin(tester, '12345');
    await tester.pumpAndSettle();
    expect(unlocked, isTrue);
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
