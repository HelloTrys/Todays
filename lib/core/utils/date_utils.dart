/// 日期工具：本项目所有日期比较都以「日」为单位，忽略时分秒。
class DateUtils2 {
  DateUtils2._();

  /// 去掉时分秒，只保留年月日。
  static DateTime dayOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// 是否同一天。
  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 当月第一天。
  static DateTime firstDayOfMonth(DateTime date) =>
      DateTime(date.year, date.month, 1);

  /// 当月天数。
  static int daysInMonth(DateTime date) {
    final next = date.month == 12
        ? DateTime(date.year + 1, 1, 1)
        : DateTime(date.year, date.month + 1, 1);
    return next.subtract(const Duration(days: 1)).day;
  }

  /// 月历网格第一格的日期。
  /// [weekStartDay] 0=周日开始，1=周一开始。
  static DateTime calendarGridStart(DateTime month, int weekStartDay) {
    final first = firstDayOfMonth(month);
    // Dart weekday：周一=1 … 周日=7。
    final weekdayIndex =
        weekStartDay == 1 ? first.weekday - 1 : first.weekday % 7;
    return first.subtract(Duration(days: weekdayIndex));
  }

  /// 中文星期（周一…周日）。
  static String weekdayZh(DateTime date) {
    const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return names[date.weekday - 1];
  }

  /// 「2026年12月6日」格式。
  static String formatFull(DateTime date) =>
      '${date.year}年${date.month}月${date.day}日';

  /// 「12月6日」格式。
  static String formatShort(DateTime date) => '${date.month}月${date.day}日';

  /// 数据库日期键：yyyy-MM-dd（daily_moods.date 唯一键的基础）。
  static String dateKey(DateTime date) {
    final d = dayOnly(date);
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  /// 往年今日：同月同日的往年日期列表（由近到远，最多 [years] 年）。
  static List<DateTime> pastYearsSameDay(DateTime date, {int years = 5}) {
    final result = <DateTime>[];
    for (var i = 1; i <= years; i++) {
      final y = DateTime(date.year - i, date.month, date.day);
      // 2 月 29 日在平年不存在时跳过。
      if (y.month == date.month && y.day == date.day) result.add(y);
    }
    return result;
  }
}
