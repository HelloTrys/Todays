import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart'
    show AndroidAuthMessages;
import 'package:local_auth_darwin/local_auth_darwin.dart' show IOSAuthMessages;
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart'
    show AuthMessages;
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/security/app_lock.dart';

class _FakeSettingsRepository implements SettingsRepository {
  final Map<String, String> store = {};
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}

/// 可编程的 local_auth 替身：模拟指纹可用 / 未录入 / 不支持 /
/// 验证成功 / 取消 / 抛 PlatformException。
class _FakeLocalAuth extends LocalAuthentication {
  bool deviceSupported = true;
  bool canCheck = true;
  List<BiometricType> types = [BiometricType.fingerprint];
  bool authResult = true;
  PlatformException? authError;
  int authenticateCalls = 0;
  Iterable<AuthMessages> lastAuthMessages = const [];

  @override
  Future<bool> isDeviceSupported() async => deviceSupported;

  @override
  Future<bool> get canCheckBiometrics async => canCheck;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => types;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<AuthMessages> authMessages = const <AuthMessages>[],
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    authenticateCalls++;
    lastAuthMessages = authMessages;
    final error = authError;
    if (error != null) throw error;
    return authResult;
  }
}

void main() {
  AppLockService serviceWith(_FakeLocalAuth auth) =>
      AppLockService(_FakeSettingsRepository(), auth: auth);

  test('指纹已录入：可用性为 available 且带指纹类型', () async {
    final status = await serviceWith(_FakeLocalAuth()).checkBiometric();
    expect(status.availability, BiometricAvailability.available);
    expect(status.types, [BiometricType.fingerprint]);
  });

  test('有硬件但没录入指纹：notEnrolled，提示回退密码', () async {
    final auth = _FakeLocalAuth()..types = [];
    final status = await serviceWith(auth).checkBiometric();
    expect(status.availability, BiometricAvailability.notEnrolled);
  });

  test('设备不支持：notSupported', () async {
    final auth = _FakeLocalAuth()
      ..deviceSupported = false
      ..canCheck = false
      ..types = [];
    final status = await serviceWith(auth).checkBiometric();
    expect(status.availability, BiometricAvailability.notSupported);
  });

  test('指纹验证成功返回 success', () async {
    final result = await serviceWith(_FakeLocalAuth()).authenticateBiometric();
    expect(result.outcome, BiometricAuthOutcome.success);
    expect(result.isSuccess, isTrue);
  });

  test('指纹弹窗文案全中文（Android + iOS）', () async {
    final auth = _FakeLocalAuth();
    await serviceWith(auth).authenticateBiometric();
    final android =
        auth.lastAuthMessages.whereType<AndroidAuthMessages>().single;
    expect(android.cancelButton, '取消');
    expect(android.signInTitle, '指纹解锁');
    expect(android.biometricHint, contains('指纹'));
    expect(android.goToSettingsButton, '去设置');
    final ios = auth.lastAuthMessages.whereType<IOSAuthMessages>().single;
    expect(ios.cancelButton, '取消');
    expect(ios.localizedFallbackTitle, '使用密码');
  });

  test('指纹验证取消返回 cancelled 并带重试提示', () async {
    final auth = _FakeLocalAuth()..authResult = false;
    final result = await serviceWith(auth).authenticateBiometric();
    expect(result.outcome, BiometricAuthOutcome.cancelled);
    expect(result.message, contains('重试'));
  });

  test('PlatformException LockedOut 分类为 lockedOut', () async {
    final auth = _FakeLocalAuth()
      ..authError = PlatformException(code: 'LockedOut');
    final result = await serviceWith(auth).authenticateBiometric();
    expect(result.outcome, BiometricAuthOutcome.lockedOut);
    expect(result.message, contains('密码'));
  });

  test('PlatformException NotEnrolled 分类为 notAvailable', () async {
    final auth = _FakeLocalAuth()
      ..authError = PlatformException(code: 'NotEnrolled');
    final result = await serviceWith(auth).authenticateBiometric();
    expect(result.outcome, BiometricAuthOutcome.notAvailable);
  });
}
