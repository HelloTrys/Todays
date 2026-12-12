import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/system/app_settings_opener.dart';
import 'package:todays/presentation/home/widgets/year_month_picker.dart';

void main() {
  group('parseYearMonth 手动输入年月校验', () {
    test('合法输入返回当月 1 号', () {
      expect(parseYearMonth('2026', '12'), DateTime(2026, 12, 1));
      expect(parseYearMonth(' 2028 ', ' 3 '), DateTime(2028, 3, 1));
      expect(parseYearMonth('2030', '1'), DateTime(2030, 1, 1));
    });

    test('月份越界返回 null', () {
      expect(parseYearMonth('2026', '0'), isNull);
      expect(parseYearMonth('2026', '13'), isNull);
      expect(parseYearMonth('2026', ''), isNull);
    });

    test('年份越界或非数字返回 null', () {
      expect(parseYearMonth('1899', '12'), isNull);
      expect(parseYearMonth('2101', '1'), isNull);
      expect(parseYearMonth('abc', '12'), isNull);
      expect(parseYearMonth('', '12'), isNull);
    });
  });

  group('ReminderService 时区与排程时间', () {
    test('init 后本地时区解析出的偏移与设备一致', () async {
      // 测试环境没有通知平台，init 返回 false，但时区库已就绪。
      await ReminderService.init();
      final loc = ReminderService.resolveLocalLocation();
      expect(loc.currentTimeZone.offset,
          DateTime.now().timeZoneOffset.inMilliseconds);
    });

    test('nextInstance：当天未到点排今天，已过排明天', () async {
      await ReminderService.init();
      final now = tz.TZDateTime(tz.local, 2026, 12, 8, 19, 0);
      expect(
        ReminderService.nextInstance(20, 0, now),
        tz.TZDateTime(tz.local, 2026, 12, 8, 20, 0),
      );
      expect(
        ReminderService.nextInstance(18, 0, now),
        tz.TZDateTime(tz.local, 2026, 12, 9, 18, 0),
      );
    });

    test('nextInstance：正好到点排今天，不跳到明天', () async {
      await ReminderService.init();
      final now = tz.TZDateTime(tz.local, 2026, 12, 8, 20, 0);
      expect(
        ReminderService.nextInstance(20, 0, now),
        tz.TZDateTime(tz.local, 2026, 12, 8, 20, 0),
      );
    });
  });

  group('ReminderService 排程失败要分得清原因', () {
    test('测试环境无通知平台：scheduleDaily 报排程失败，不是权限被拒', () async {
      final result = await ReminderService.scheduleDaily(
        time: '20:00',
        text: '',
      );
      expect(result.ok, isFalse);
      expect(result.failure, ReminderScheduleFailure.schedulingFailed);
    });

    test('测试环境无通知平台：sendCustomNotification 同样报排程失败', () async {
      final result = await ReminderService.sendCustomNotification(body: '喝水');
      expect(result.ok, isFalse);
      expect(result.failure, ReminderScheduleFailure.schedulingFailed);
    });

    test('ensureScheduled 关着时直接返回，不抛异常', () async {
      await ReminderService.ensureScheduled(
        enabled: false,
        time: '20:00',
        text: '',
      );
    });

    test('通知小图标必须用专用纯白剪影 drawable，不能用启动图标', () {
      // 启动图标是全彩 RGB 图，当通知 small icon 用会在部分机型上
      // 渲染异常，极端时接收器里 notify() 抛异常杀进程（闹钟到点
      // 通知不出来 + App 崩溃）。此测试锁死该约定。
      expect(ReminderService.notificationIcon, '@drawable/ic_notification');
      expect(ReminderService.notificationIcon, isNot(contains('mipmap')));
      expect(ReminderService.notificationIcon, isNot(contains('ic_launcher')));
    });

    test('时间字符串非法时 scheduleDaily 不抛异常，只报排程失败', () async {
      final result = await ReminderService.scheduleDaily(
        time: 'abc',
        text: '',
      );
      expect(result.ok, isFalse);
      expect(result.failure, ReminderScheduleFailure.schedulingFailed);
    });

    test('并发调两次 sendCustomNotification 不抛异常', () async {
      final results = await Future.wait([
        ReminderService.sendCustomNotification(body: '喝水'),
        ReminderService.sendCustomNotification(body: '喝水'),
      ]);
      expect(results, hasLength(2));
      for (final r in results) {
        expect(r.ok, isFalse);
        expect(r.failure, ReminderScheduleFailure.schedulingFailed);
      }
    });
  });

  group('ReminderService 自定义通知', () {
    test('正文为空时不排程，报排程失败', () async {
      final result = await ReminderService.sendCustomNotification(body: '   ');
      expect(result.ok, isFalse);
      expect(result.failure, ReminderScheduleFailure.schedulingFailed);
    });

    test('定时时间今天未过排今天，已过排明天', () {
      final now = DateTime(2026, 12, 12, 10, 30);
      expect(
        ReminderService.nextOneOffTime(hour: 11, minute: 0, now: now),
        DateTime(2026, 12, 12, 11),
      );
      expect(
        ReminderService.nextOneOffTime(hour: 10, minute: 30, now: now),
        DateTime(2026, 12, 13, 10, 30),
      );
      expect(
        ReminderService.nextOneOffTime(hour: 9, minute: 0, now: now),
        DateTime(2026, 12, 13, 9),
      );
    });
  });

  group('ReminderService 精确闹钟模式选择与降级', () {
    test('已获精确闹钟权限时使用 exactAllowWhileIdle', () {
      const status = ReminderPermissionStatus(
        exactAlarmsGranted: true,
        batteryOptimizationIgnored: false,
      );
      expect(
        ReminderService.alarmModeForStatus(status),
        ReminderAlarmMode.exact,
      );
      expect(
        ReminderAlarmMode.exact.androidScheduleMode,
        AndroidScheduleMode.exactAllowWhileIdle,
      );
    });

    test('未获精确闹钟权限时降级普通模式', () {
      const status = ReminderPermissionStatus(
        exactAlarmsGranted: false,
        batteryOptimizationIgnored: true,
      );
      expect(
        ReminderService.alarmModeForStatus(status),
        ReminderAlarmMode.inexact,
      );
      expect(
        ReminderAlarmMode.inexact.androidScheduleMode,
        AndroidScheduleMode.inexactAllowWhileIdle,
      );
    });

    test('权限状态未知时保守降级普通模式', () {
      expect(
        ReminderService.alarmModeForStatus(null),
        ReminderAlarmMode.inexact,
      );
    });

    test('只有精确模式失败后才降级重试', () {
      expect(
        ReminderService.shouldFallbackAfterFailure(ReminderAlarmMode.exact),
        isTrue,
      );
      expect(
        ReminderService.shouldFallbackAfterFailure(ReminderAlarmMode.inexact),
        isFalse,
      );
    });
  });

  group('ReminderService nextInstance 边界', () {
    test('目标时间前 1 秒排今天，不跳到明天', () async {
      await ReminderService.init();
      final now = tz.TZDateTime(tz.local, 2026, 12, 8, 19, 59, 59);
      expect(
        ReminderService.nextInstance(20, 0, now),
        tz.TZDateTime(tz.local, 2026, 12, 8, 20, 0),
      );
    });

    test('resolveLocalLocation 不抛异常且偏移与设备一致', () {
      final loc = ReminderService.resolveLocalLocation();
      expect(loc.currentTimeZone.offset,
          DateTime.now().timeZoneOffset.inMilliseconds);
      expect(loc.name, isNotEmpty);
    });
  });
}
