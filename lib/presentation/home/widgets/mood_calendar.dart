import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/presentation/home/widgets/year_month_picker.dart';

/// 心情月历（首页上半部分，包在纯色面板里，自身不再留横向边距）。
///
/// - 默认显示当前月份，支持左右滑动切换月份；
/// - 今天有清晰标识；选中日期有轻微动画；
/// - 有心情的日期显示心情颜色（圆形背景）；
/// - 有日记的日期显示小圆点；
/// - 周起始日可在设置中切换（周日 / 周一）。
class MoodCalendar extends ConsumerStatefulWidget {
  const MoodCalendar({
    super.key,
    required this.month,
    required this.selectedDate,
    required this.onMonthChanged,
    required this.onDateSelected,
  });

  final DateTime month;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onDateSelected;

  @override
  ConsumerState<MoodCalendar> createState() => _MoodCalendarState();
}

class _MoodCalendarState extends ConsumerState<MoodCalendar> {
  /// 切换方向：1 表示往后翻月（新月份从右侧平移滑入），
  /// -1 表示往前翻月（新月份从左侧平移滑入）。
  int _direction = 1;

  @override
  void didUpdateWidget(covariant MoodCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.month != oldWidget.month) {
      _direction = widget.month.isAfter(oldWidget.month) ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final month = widget.month;
    final selectedDate = widget.selectedDate;
    final weekStartDay = ref.watch(weekStartDayProvider);
    final moodsAsync = ref.watch(monthMoodsProvider(month));
    final entryDatesAsync = ref.watch(monthEntryDatesProvider(month));
    final moods = moodsAsync.valueOrNull ?? {};
    final entryDates = entryDatesAsync.valueOrNull ?? {};

    final gridStart = DateUtils2.calendarGridStart(month, weekStartDay);
    final weekdays = weekStartDay == 1
        ? ['一', '二', '三', '四', '五', '六', '日']
        : ['日', '一', '二', '三', '四', '五', '六'];
    final today = DateUtils2.dayOnly(DateTime.now());

    return Column(
      children: [
        // 月份切换：点中间年月标题弹出快速选择器（滚轮选年 + 点选月 + 手动输入）
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => widget.onMonthChanged(
                  DateTime(month.year, month.month - 1, 1)),
            ),
            InkWell(
              onTap: () async {
                final picked = await showYearMonthPicker(context, month);
                if (picked != null) widget.onMonthChanged(picked);
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${month.year}年 ${month.month}月',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.arrow_drop_down,
                      size: 20,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => widget.onMonthChanged(
                  DateTime(month.year, month.month + 1, 1)),
            ),
          ],
        ),
        // 星期头 + 日期格：切换月份时平面左右平移滑入/滑出
        //（只有平移，无淡入淡出、无缩放、无旋转），方向与翻月方向一致。
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeOut,
          transitionBuilder: (Widget child, Animation<double> animation) {
            // 平面左右平移（只有平移，无淡入淡出、无缩放、无旋转），
            // 方向与翻月方向一致，像卡片左右滑动。
            //
            // 注意：不能用 SlideTransition + 固定 tween——AnimatedSwitcher 会
            // 缓存每个子项的过渡 widget，退场时不会重新执行 transitionBuilder，
            // 所以按 animation.status 区分入场/退场的 tween 在退场时根本不会
            // 生效，旧月份会被冻结成入场方向的 tween、退场走向与入场同一侧，
            // 这就是上一轮方向反了的根因。这里改用 AnimatedBuilder 每帧实时
            // 求值：入场（forward）从 +direction 侧滑入原位；退场（reverse）
            // 从原位滑向 -direction 侧，两者同向移动。
            return AnimatedBuilder(
              animation: animation,
              builder: (context, child) {
                final t = animation.value;
                final isOutgoing =
                    animation.status == AnimationStatus.reverse;
                final dx = isOutgoing
                    ? -_direction * (1 - t)
                    : _direction * (1 - t);
                // FractionalTranslation 按子项尺寸比例平移（与 SlideTransition
                // 同义），Transform.translate 的 offset 是逻辑像素、不能用。
                return FractionalTranslation(
                  translation: Offset(dx, 0),
                  child: child,
                );
              },
              child: child,
            );
          },
          child: Column(
            key: ValueKey(month),
            children: [
              // 星期头：每格之间留 2 间隔，与下面日期格的
              // crossAxisSpacing（2）同几何——之前这里是 7 个无间隔的
              // Expanded（每格 W/7），日期格却是 (W-12)/7，星期文字中心
              // 与日期数字中心逐列漂移，最右列差约 11px。
              Row(
                children: [
                  for (var i = 0; i < weekdays.length; i++) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(
                      child: Center(
                        child: Text(weekdays[i],
                            style: Theme.of(context).textTheme.bodySmall),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              // 6 行 x 7 列日期格，支持左右滑动切月
              GestureDetector(
                onHorizontalDragEnd: (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  if (velocity < 0) {
                    widget.onMonthChanged(
                        DateTime(month.year, month.month + 1, 1));
                  } else if (velocity > 0) {
                    widget.onMonthChanged(
                        DateTime(month.year, month.month - 1, 1));
                  }
                },
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                    childAspectRatio: 1,
                  ),
                  itemCount: 42,
                  itemBuilder: (context, index) {
                    final date = gridStart.add(Duration(days: index));
                    final inMonth = date.month == month.month;
                    final isToday = DateUtils2.isSameDay(date, today);
                    final isSelected =
                        DateUtils2.isSameDay(date, selectedDate);
                    final mood = moods[DateUtils2.dayOnly(date)];
                    final moodDef =
                        mood == null ? null : Moods.byId(mood.moodTypeId);
                    final hasEntry =
                        entryDates.contains(DateUtils2.dayOnly(date));

                    return GestureDetector(
                      onTap: () => widget.onDateSelected(date),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          color: moodDef?.color.withOpacity(0.35),
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary,
                                  width: 2)
                              : null,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Text(
                              '${date.day}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: isToday
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: inMonth
                                    ? Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.color
                                    : Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.color,
                              ),
                            ),
                            if (hasEntry)
                              Positioned(
                                bottom: 4,
                                child: Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: moodDef?.color ??
                                        Theme.of(context)
                                            .colorScheme
                                            .primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
