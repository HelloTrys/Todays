import 'package:flutter_test/flutter_test.dart';
import 'package:todays/core/utils/date_utils.dart';

void main() {
  group('DateUtils2', () {
    test('dayOnly 去掉时分秒', () {
      final d = DateUtils2.dayOnly(DateTime(2026, 12, 6, 15, 30, 45));
      expect(d, DateTime(2026, 12, 6));
    });

    test('isSameDay 同一天判定', () {
      expect(
        DateUtils2.isSameDay(
            DateTime(2026, 12, 6, 8), DateTime(2026, 12, 6, 23)),
        isTrue,
      );
      expect(
        DateUtils2.isSameDay(
            DateTime(2026, 12, 6), DateTime(2026, 12, 7)),
        isFalse,
      );
    });

    test('daysInMonth 闰年 2 月 29 天', () {
      expect(DateUtils2.daysInMonth(DateTime(2024, 2, 1)), 29);
      expect(DateUtils2.daysInMonth(DateTime(2025, 2, 1)), 28);
      expect(DateUtils2.daysInMonth(DateTime(2026, 12, 1)), 31);
    });

    test('calendarGridStart 周日起始：2026-12-01 是周二，第一格为 11-29 周日', () {
      final start =
          DateUtils2.calendarGridStart(DateTime(2026, 12, 1), 0);
      expect(start, DateTime(2026, 11, 29));
    });

    test('calendarGridStart 周一起始：2026-12-01 是周二，第一格为 11-30 周一', () {
      final start =
          DateUtils2.calendarGridStart(DateTime(2026, 12, 1), 1);
      expect(start, DateTime(2026, 11, 30));
    });

    test('dateKey 格式 yyyy-MM-dd', () {
      expect(DateUtils2.dateKey(DateTime(2026, 12, 6)), '2026-12-06');
    });

    test('pastYearsSameDay 跳过不存在的 2 月 29 日', () {
      final days = DateUtils2.pastYearsSameDay(DateTime(2028, 2, 29),
          years: 5);
      // 2027/2026/2025/2024：只有 2024 是闰年
      expect(days, [DateTime(2024, 2, 29)]);
    });
  });
}
