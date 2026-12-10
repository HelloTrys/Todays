import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:todays/infrastructure/notifications/reminder_service.dart';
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

    test('测试环境无通知平台：sendTestReminder 同样报排程失败', () async {
      final result = await ReminderService.sendTestReminder();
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
  });
}
