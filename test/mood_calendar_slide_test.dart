import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/presentation/home/widgets/mood_calendar.dart';

/// 内存版设置仓储（周起始日 provider 要读它）。
class _FakeSettingsRepository implements SettingsRepository {
  final Map<String, String> store = {};
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async {
    store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    store.remove(key);
  }
}

class _CalendarHarness extends StatefulWidget {
  const _CalendarHarness();
  @override
  State<_CalendarHarness> createState() => _CalendarHarnessState();
}

class _CalendarHarnessState extends State<_CalendarHarness> {
  DateTime month = DateTime(2026, 12, 1);

  @override
  Widget build(BuildContext context) {
    return MoodCalendar(
      month: month,
      selectedDate: DateTime(2026, 12, 8),
      onMonthChanged: (m) => setState(() => month = m),
      onDateSelected: (_) {},
    );
  }
}

Future<void> _pumpCalendar(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsRepositoryProvider
            .overrideWithValue(_FakeSettingsRepository()),
        monthMoodsProvider.overrideWith(
            (ref, month) async => <DateTime, DailyMood>{}),
        monthEntryDatesProvider.overrideWith(
            (ref, month) async => <DateTime>{}),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: _CalendarHarness()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 当前树里全部 FractionalTranslation 的横向偏移（动画进行中应恰好 2 个：
/// 一个入场、一个退场）。
List<double> _slideOffsets(WidgetTester tester) {
  return tester
      .widgetList<FractionalTranslation>(find.byType(FractionalTranslation))
      .map((t) => t.translation.dx)
      .toList();
}

void main() {
  testWidgets('左滑：去下个月，新月从右侧滑入、旧月向左滑出', (tester) async {
    await _pumpCalendar(tester);
    expect(find.text('2026年 12月'), findsOneWidget);

    // 手指向左滑（内容向左走）→ 下个月。
    await tester.fling(find.byType(GridView), const Offset(-400, 0), 1000);
    // fling 返回时月份切换还没构建出来：先 pump 一帧启动动画，
    // 再推进 110ms 采样动画中途（220ms 动效，走到一半）。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));

    expect(find.text('2027年 1月'), findsOneWidget);
    final offsets = _slideOffsets(tester);
    expect(offsets.length, 2);
    // 入场的新月份：从右侧 (dx=1) 滑向原位，应在 (0, 1) 之间；
    // 退场的旧月份：从原位滑向左侧 (dx=-1)，应在 (-1, 0) 之间。
    expect(offsets.any((dx) => dx > 0 && dx < 1), isTrue);
    expect(offsets.any((dx) => dx > -1 && dx < 0), isTrue);
  });

  testWidgets('右滑：去上个月，新月从左侧滑入、旧月向右滑出', (tester) async {
    await _pumpCalendar(tester);
    expect(find.text('2026年 12月'), findsOneWidget);

    // 手指向右滑（内容向右走）→ 上个月。
    await tester.fling(find.byType(GridView), const Offset(400, 0), 1000);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));

    expect(find.text('2026年 11月'), findsOneWidget);
    final offsets = _slideOffsets(tester);
    expect(offsets.length, 2);
    // 入场的新月份：从左侧 (dx=-1) 滑向原位，应在 (-1, 0) 之间；
    // 退场的旧月份：从原位滑向右侧 (dx=1)，应在 (0, 1) 之间。
    expect(offsets.any((dx) => dx > -1 && dx < 0), isTrue);
    expect(offsets.any((dx) => dx > 0 && dx < 1), isTrue);
  });
}
