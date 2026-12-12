import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart'
    show AndroidAuthMessages;
import 'package:local_auth_darwin/local_auth_darwin.dart' show IOSAuthMessages;
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/l10n/app_strings.dart';

/// 生物识别可用性：区分“能用 / 没录入 / 设备不支持 / 检查出错”，
/// 锁屏据此给明确提示并回退 PIN，不再静默没反应。
enum BiometricAvailability { available, notEnrolled, notSupported, error }

/// 一次可用性检查的结果（含设备已录入的生物识别类型，仅类型名，
/// 不含任何生物特征数据）。
class BiometricStatus {
  const BiometricStatus(this.availability, [this.types = const []]);

  final BiometricAvailability availability;
  final List<BiometricType> types;

  bool get isAvailable => availability == BiometricAvailability.available;
}

/// 一次生物识别验证的结果。
enum BiometricAuthOutcome {
  success,

  /// 用户取消或验证未通过（系统弹窗返回 false）。
  cancelled,

  /// 设备不支持或未录入指纹。
  notAvailable,

  /// 尝试次数过多被系统暂时锁定。
  lockedOut,

  /// 其他错误（错误码见日志）。
  error,
}

class BiometricAuthResult {
  const BiometricAuthResult(this.outcome, [this.message]);

  final BiometricAuthOutcome outcome;

  /// 给用户看的提示（成功时为 null）。
  final String? message;

  bool get isSuccess => outcome == BiometricAuthOutcome.success;
}

/// 应用锁：PIN + 生物识别（指纹）。
///
/// PIN 只存 SHA-256 哈希（crypto 包，成熟算法，不自研加密）。
/// 生物识别由 local_auth 完成，不由本应用保存生物信息。
///
/// 注意：local_auth 在安卓上要求宿主 Activity 继承
/// FlutterFragmentActivity（见 MainActivity.kt），普通
/// FlutterActivity 会让 authenticate 直接返回
/// ERROR_NOT_FRAGMENT_ACTIVITY、系统弹窗根本调不起来——
/// 这正是 2026-12-11“指纹识别没反应”的根因之一。
class AppLockService {
  AppLockService(this._settings, {LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final SettingsRepository _settings;
  final LocalAuthentication _auth;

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
    // 单独存位数：锁屏圆点数量要与密码位数一致（4 位 4 个圆点），
    // 而哈希里看不出位数。
    await _settings.set(SettingKeys.appLockPinLength, pin.length.toString());
    await setEnabled(true);
  }

  /// 已保存 PIN 的位数；旧版本设的 PIN 没存位数时返回 null，
  /// 锁屏先按 6 位显示、输满 4 位起逐位自动校验，
  /// 首次解锁成功后由 [verifyPin] 回填位数。
  Future<int?> get pinLength async {
    final value = await _settings.get(SettingKeys.appLockPinLength);
    final length = value == null ? null : int.tryParse(value);
    if (length == null || length < 4 || length > 6) return null;
    return length;
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _settings.get(SettingKeys.appLockPinHash);
    if (stored == null) return false;
    final hash = sha256.convert(utf8.encode('todays-pin:$pin')).toString();
    final ok = hash == stored;
    if (ok && await pinLength != pin.length) {
      // 回填位数（旧版本 PIN 或位数记录丢失时），下次锁屏
      // 圆点数量就与密码位数一致了。
      await _settings.set(SettingKeys.appLockPinLength, pin.length.toString());
    }
    return ok;
  }

  /// 检查生物识别可用性，全过程记日志（只记事件、类型与结果，
  /// 不记任何生物特征数据）。
  Future<BiometricStatus> checkBiometric() async {
    try {
      final deviceSupported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      final types = await _auth.getAvailableBiometrics();
      AppLogger.info(
        'biometric',
        '可用性检查：isDeviceSupported=$deviceSupported，'
            'canCheckBiometrics=$canCheck，'
            'availableTypes=${types.map((t) => t.name).toList()}',
      );
      if (!deviceSupported && !canCheck) {
        return const BiometricStatus(BiometricAvailability.notSupported);
      }
      if (types.isEmpty) {
        // 有硬件但没录入指纹：提示用户去系统设置录入，先用 PIN。
        return const BiometricStatus(BiometricAvailability.notEnrolled);
      }
      return BiometricStatus(BiometricAvailability.available, types);
    } catch (e, st) {
      AppLogger.error('biometric', '可用性检查抛异常', e, st);
      return const BiometricStatus(BiometricAvailability.error);
    }
  }

  /// 调系统指纹验证。结果分类返回，锁屏据此提示或回退 PIN；
  /// 不再像旧版那样把一切失败吞成一个 false 让用户觉得没反应。
  Future<BiometricAuthResult> authenticateBiometric() async {
    final s = AppStrings.current;
    AppLogger.info('biometric', '指纹验证开始');
    try {
      final ok = await _auth.authenticate(
        localizedReason: s.fpReason,
        // 系统指纹弹窗文案全中文：不传 authMessages 时插件用
        // 英文默认值（Cancel / Verify identity 等），用户反馈
        // 弹窗里出现英文看着别扭。
        authMessages: [
          AndroidAuthMessages(
            signInTitle: s.fpTitle,
            biometricHint: s.fpHint,
            biometricNotRecognized: s.fpNotRecognized,
            biometricSuccess: s.fpSuccess,
            biometricRequiredTitle: s.fpRequiredTitle,
            cancelButton: s.cancel,
            deviceCredentialsRequiredTitle: s.fpDeviceCredTitle,
            deviceCredentialsSetupDescription: s.fpDeviceCredDesc,
            goToSettingsButton: s.goSettings,
            goToSettingsDescription: s.fpGoSettingsDesc,
          ),
          IOSAuthMessages(
            cancelButton: s.cancel,
            localizedFallbackTitle: s.usePassword,
            goToSettingsButton: s.goSettings,
            goToSettingsDescription: s.biometricSetupDesc,
            lockOut: s.biometricLockedOut,
          ),
        ],
        options: const AuthenticationOptions(
          biometricOnly: true,
          // 验证途中切到后台再回来时不直接判失败。
          stickyAuth: true,
          // 普通解锁不需要“确认”步骤，指纹对上即通过。
          sensitiveTransaction: false,
        ),
      );
      if (ok) {
        AppLogger.info('biometric', '指纹验证成功');
        return const BiometricAuthResult(BiometricAuthOutcome.success);
      }
      AppLogger.info('biometric', '指纹验证未通过或被取消');
      return BiometricAuthResult(
        BiometricAuthOutcome.cancelled,
        AppStrings.current.fingerprintNotPassed,
      );
    } on PlatformException catch (e, st) {
      AppLogger.error(
        'biometric',
        '指纹验证抛 PlatformException：code=${e.code}，message=${e.message}',
        e,
        st,
      );
      return switch (e.code) {
        'NotAvailable' || 'NotEnrolled' => BiometricAuthResult(
            BiometricAuthOutcome.notAvailable,
            s.fingerprintNotEnrolled,
          ),
        'LockedOut' || 'PermanentlyLockedOut' => BiometricAuthResult(
            BiometricAuthOutcome.lockedOut,
            s.fingerprintLockedOut,
          ),
        _ => BiometricAuthResult(
            BiometricAuthOutcome.error,
            s.fingerprintFailed,
          ),
      };
    } catch (e, st) {
      AppLogger.error('biometric', '指纹验证抛异常', e, st);
      return BiometricAuthResult(
        BiometricAuthOutcome.error,
        s.fingerprintFailed,
      );
    }
  }
}
