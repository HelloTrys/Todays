import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// 每日提醒服务（本地通知，不依赖网络）。
///
/// 之前版本的问题（2026-12-08 实测定位）：
/// - `main.dart` 从没调过 `tz.initializeTimeZones()`，`tz.local` 是
///   `late` 变量，`scheduleDaily` 一调就抛 LateInitializationError，
///   提醒永远排不上去，开关看着开了、实际从不响；
/// - 用 `AndroidScheduleMode.exactAllowWhileIdle`，Android 12+ 需要
///   SCHEDULE_EXACT_ALARM 权限，Manifest 里没声明，同样会抛；
/// - Android 13+ 需要 POST_NOTIFICATIONS 权限，从没声明也没请求。
///
/// 现在：init 里先初始化时区库并按设备时区设定本地时区，排程改用
/// `inexactAllowWhileIdle`（每天固定时间提醒不需要精确闹钟权限），
/// 顺带请求通知权限；所有入口都返回 bool / 吞掉平台异常，调用方
/// （设置页）能据此回滚 UI 并提示用户，而不是静默失败。
class ReminderService {
  ReminderService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;
  static bool _tzReady = false;

  /// 初始化时区库 + 通知插件。成功返回 true；平台不可用
  /// （如测试环境）返回 false，不抛异常。
  static Future<bool> init() async {
    if (_initialized) return true;
    try {
      _ensureTimeZone();
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: ios),
      );
      // Android 13+：请求通知权限（Manifest 里已声明
      // POST_NOTIFICATIONS；无权限时提醒会静默失败）。
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _initialized = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 初始化时区数据库，并把本地时区设为设备时区。
  static void _ensureTimeZone() {
    if (_tzReady) return;
    tz.initializeTimeZones();
    tz.setLocalLocation(resolveLocalLocation());
    _tzReady = true;
  }

  /// 按设备当前时区解析出对应的 tz Location。
  ///
  /// 先试 timeZoneName 直取；取不到就按当前 UTC 偏移匹配，
  /// 优先常见地区，同偏移的时区在墙钟时间上等价（无夏令时地区
  /// 完全等价，有夏令时地区最差在切换日前后差一小时）。
  @visibleForTesting
  static tz.Location resolveLocalLocation() {
    try {
      return tz.getLocation(DateTime.now().timeZoneName);
    } catch (_) {
      // timeZoneName 是缩写（如 CST），tz 库里没有，继续往下匹配。
    }
    final offset = DateTime.now().timeZoneOffset.inMilliseconds;
    const preferred = [
      'Asia/Shanghai',
      'Asia/Taipei',
      'Asia/Hong_Kong',
      'Asia/Singapore',
      'Asia/Tokyo',
      'Asia/Seoul',
      'Europe/London',
      'Europe/Paris',
      'Europe/Berlin',
      'America/New_York',
      'America/Chicago',
      'America/Denver',
      'America/Los_Angeles',
      'Australia/Sydney',
    ];
    for (final name in preferred) {
      final loc = tz.timeZoneDatabase.locations[name];
      if (loc != null && loc.currentTimeZone.offset == offset) return loc;
    }
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == offset) return loc;
    }
    return tz.UTC;
  }

  /// 每天在 [time]（HH:mm）触发一次提醒。排程成功返回 true，
  /// 失败返回 false（调用方据此回滚开关并提示用户）。
  static Future<bool> scheduleDaily({
    required String time,
    required String text,
  }) async {
    try {
      if (!await init()) return false;
      final parts = time.split(':');
      final hour = int.tryParse(parts[0]) ?? 20;
      final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
      await _plugin.zonedSchedule(
        1001,
        'Todays',
        text.isEmpty ? '今天过得怎么样？写下此刻的想法吧。' : text,
        nextInstance(hour, minute, tz.TZDateTime.now(tz.local)),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'todays_daily',
            '每日记录提醒',
            channelDescription: '每天提醒你写日记',
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 下一次到点的时间：今天的该时间已过就排明天。
  @visibleForTesting
  static tz.TZDateTime nextInstance(
      int hour, int minute, tz.TZDateTime now) {
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  static Future<void> cancelDaily() async {
    try {
      await _plugin.cancel(1001);
    } catch (_) {
      // 取消失败不影响关闭提醒的状态写入。
    }
  }
}
