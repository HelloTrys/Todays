import 'package:flutter/services.dart';

/// 打开系统“应用详情”页（Todays 的权限 / 通知 / 电池设置入口），
/// 供提醒权限被拒等需要用户手动去设置里开权限时用。
/// 打开成功返回 true；平台不支持（iOS 无原生实现）或打开失败
/// 返回 false，不抛异常。
Future<bool> openAppSettings() async {
  const channel = MethodChannel('todays/app_settings');
  try {
    final ok = await channel.invokeMethod<bool>('openAppSettings');
    return ok ?? false;
  } catch (_) {
    return false;
  }
}
