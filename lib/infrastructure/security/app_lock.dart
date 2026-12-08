import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:local_auth/local_auth.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';

/// 应用锁：PIN + 生物识别。
///
/// PIN 只存 SHA-256 哈希（crypto 包，成熟算法，不自研加密）。
/// 生物识别由 local_auth 完成，不由本应用保存生物信息。
class AppLockService {
  AppLockService(this._settings);

  final SettingsRepository _settings;
  final LocalAuthentication _auth = LocalAuthentication();

  Future<bool> get isEnabled async =>
      (await _settings.get(SettingKeys.appLockEnabled)) == 'true';

  /// 是否已设 PIN（有哈希才算真能锁；只开了开关、没设 PIN 时不锁）。
  Future<bool> get hasPin async =>
      (await _settings.get(SettingKeys.appLockPinHash)) != null;

  Future<void> setEnabled(bool enabled) =>
      _settings.set(SettingKeys.appLockEnabled, enabled.toString());

  Future<void> setPin(String pin) async {
    final hash = sha256.convert(utf8.encode('todays-pin:$pin')).toString();
    await _settings.set(SettingKeys.appLockPinHash, hash);
    await setEnabled(true);
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _settings.get(SettingKeys.appLockPinHash);
    if (stored == null) return false;
    final hash = sha256.convert(utf8.encode('todays-pin:$pin')).toString();
    return hash == stored;
  }

  Future<bool> get canUseBiometric async {
    try {
      return await _auth.canCheckBiometrics;
    } catch (_) {
      // 无生物识别硬件、没给权限、测试环境缺插件都返回 false，不抛异常。
      return false;
    }
  }

  Future<bool> authenticateBiometric() async {
    try {
      return await _auth.authenticate(
        localizedReason: '解锁 Todays',
        options: const AuthenticationOptions(biometricOnly: true),
      );
    } catch (_) {
      return false;
    }
  }
}
