import 'package:flutter/services.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';

const MethodChannel _systemSettingsChannel =
    MethodChannel('todays/app_settings');

/// Android 提醒可靠性相关的系统状态。
///
/// - [exactAlarmsGranted]：是否已获“闹钟与提醒”精确闹钟权限；
///   Android 12 以下不需要单独授权，原生侧会返回 true。
/// - [batteryOptimizationIgnored]：应用是否已豁免电池优化；
///   Android 6 以下没有这项限制，原生侧会返回 true。
class ReminderPermissionStatus {
  const ReminderPermissionStatus({
    required this.exactAlarmsGranted,
    required this.batteryOptimizationIgnored,
  });

  final bool exactAlarmsGranted;
  final bool batteryOptimizationIgnored;
}

/// 读取精确闹钟与电池优化豁免状态。
///
/// iOS 没有对应原生实现，测试环境也可能没有通道；这些情况返回
/// null，调用方应降级为普通排程且不要展示 Android 专属状态行。
/// 本函数不抛异常。
Future<ReminderPermissionStatus?> getReminderPermissionStatus() async {
  try {
    final values = await _systemSettingsChannel
        .invokeMapMethod<String, dynamic>('getReminderPermissionStatus');
    if (values == null) {
      AppLogger.warn('reminder', '提醒权限状态不可用：原生侧未返回状态');
      return null;
    }
    final status = ReminderPermissionStatus(
      exactAlarmsGranted: values['exactAlarmsGranted'] == true,
      batteryOptimizationIgnored: values['batteryOptimizationIgnored'] == true,
    );
    AppLogger.info(
      'reminder',
      '提醒权限状态：exactAlarmsGranted=${status.exactAlarmsGranted}，'
          'batteryOptimizationIgnored=${status.batteryOptimizationIgnored}',
    );
    return status;
  } catch (e, st) {
    AppLogger.warn('reminder', '读取提醒权限状态失败，按状态未知处理：$e');
    AppLogger.error('reminder', '读取提醒权限状态异常详情', e, st);
    return null;
  }
}

Future<bool> _openSystemSettings(String method, String label) async {
  try {
    AppLogger.info('reminder', '打开$label');
    final ok = await _systemSettingsChannel.invokeMethod<bool>(method);
    AppLogger.info('reminder', '打开$label结果：ok=${ok ?? false}');
    return ok ?? false;
  } catch (e, st) {
    AppLogger.error('reminder', '打开$label失败', e, st);
    return false;
  }
}

/// 打开系统“应用详情”页（Todays 的权限 / 通知 / 电池设置入口），
/// 供提醒权限被拒等需要用户手动去设置里开权限时用。
/// 打开成功返回 true；平台不支持（iOS 无原生实现）或打开失败
/// 返回 false，不抛异常。
Future<bool> openAppSettings() =>
    _openSystemSettings('openAppSettings', '系统应用详情页');

/// 打开系统“闹钟与提醒”精确闹钟授权页。
Future<bool> openExactAlarmSettings() =>
    _openSystemSettings('openExactAlarmSettings', '精确闹钟设置页');

/// 打开系统电池优化豁免请求页。
Future<bool> openBatteryOptimizationSettings() => _openSystemSettings(
      'openBatteryOptimizationSettings',
      '电池优化豁免设置页',
    );
