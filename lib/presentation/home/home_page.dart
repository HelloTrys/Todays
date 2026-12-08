import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/presentation/editor/editor_page.dart';
import 'package:todays/presentation/home/daily_quote_loader.dart';
import 'package:todays/presentation/home/widgets/diary_card.dart';
import 'package:todays/presentation/home/widgets/mood_calendar.dart';
import 'package:todays/presentation/settings/settings_page.dart';

/// 首页：上方心情日历，下方日记列表，同一页面（需求文档 §五，不可颠倒）。
///
/// 布局比例：日历约 45%，日记约 55%；日记列表独立滚动，日历保持稳定。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(selectedDateProvider);
    final month = ref.watch(visibleMonthProvider);
    final entriesAsync = ref.watch(entriesForSelectedDateProvider);
    final moodAsync = ref.watch(moodForSelectedDateProvider);
    final quoteEnabled = ref.watch(dailyQuoteEnabledProvider);

    return Scaffold(
      // 内容延伸到状态栏区域：顶部不留 SafeArea，品牌栏自己留出
      // 状态栏高度，背景（脚手架底色）透过透明状态栏显示。
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // ---- 顶部品牌栏 ----
            // 右侧留 8：设置图标字形右缘落在 20 基线上（8 内边距 +
            // 图标按钮 8 内边距 + 字形 12 内缩 = 20），与左侧文字对齐。
            Padding(
              padding: EdgeInsets.fromLTRB(AppTheme.paddingPage,
                  MediaQuery.paddingOf(context).top + 8, 8, 4),
              child: Row(
                children: [
                  Text('Todays', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(width: 8),
                  Text(
                    '${month.year}年${month.month}月',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.calendar_today_outlined),
                    tooltip: '回到今天',
                    onPressed: () {
                      final today = DateUtils2.dayOnly(DateTime.now());
                      ref.read(selectedDateProvider.notifier).state = today;
                      ref.read(visibleMonthProvider.notifier).state =
                          DateTime(today.year, today.month, 1);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.settings_outlined),
                    tooltip: '设置',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SettingsPage()),
                      );
                    },
                  ),
                ],
              ),
            ),
            // ---- 上半部分：心情日历（磨玻璃面板，静态表面，真实模糊） ----
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.paddingPage),
              child: GlassCard(
                blur: AppTheme.glassBlur,
                padding: const EdgeInsets.all(12),
                child: MoodCalendar(
                  month: month,
                  selectedDate: selectedDate,
                  onMonthChanged: (m) {
                    ref.read(visibleMonthProvider.notifier).state = m;
                  },
                  onDateSelected: (d) {
                    ref.read(selectedDateProvider.notifier).state = d;
                    final m = DateTime(d.year, d.month, 1);
                    if (m != ref.read(visibleMonthProvider)) {
                      ref.read(visibleMonthProvider.notifier).state = m;
                    }
                  },
                ),
              ),
            ),
            // ---- 每日一句（可关闭）----
            if (quoteEnabled) const _DailyQuote(),
            // ---- 下半部分：日记区域 ----
            _DayHeader(
              date: selectedDate,
              moodAsync: moodAsync,
              countAsync: entriesAsync,
            ),
            Expanded(
              child: entriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('读取失败：$e')),
                data: (entries) {
                  if (entries.isEmpty) {
                    return const _EmptyState();
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: DiaryCard(entry: entries[index]),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      // ---- 右下角悬浮新增按钮 ----
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => EditorPage(initialDate: selectedDate),
            ),
          );
          refreshHome(ref);
        },
        tooltip: '写日记',
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// 选中日期的头部：日期、星期、当天主要心情、日记数量。
class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.date,
    required this.moodAsync,
    required this.countAsync,
  });

  final DateTime date;
  final AsyncValue<dynamic> moodAsync;
  final AsyncValue<dynamic> countAsync;

  @override
  Widget build(BuildContext context) {
    final mood = moodAsync.valueOrNull;
    final moodDef = mood == null ? null : Moods.byId(mood.moodTypeId as String);
    final count = countAsync.valueOrNull?.length ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Row(
        children: [
          Text(
            DateUtils2.formatFull(date),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(width: 8),
          Text(DateUtils2.weekdayZh(date),
              style: Theme.of(context).textTheme.bodySmall),
          const Spacer(),
          if (moodDef != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: moodDef.color.withOpacity(0.18),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: moodDef.color.withOpacity(0.35)),
              ),
              child: Text(moodDef.name,
                  style: TextStyle(color: moodDef.color, fontSize: 13)),
            ),
          const SizedBox(width: 8),
          Text('$count 篇日记', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// 空状态：「今天还没有留下文字，写下此刻的想法吧。」
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.edit_note_outlined,
                size: 48, color: Theme.of(context).textTheme.bodySmall?.color),
            const SizedBox(height: 16),
            Text(
              '今天还没有留下文字，写下此刻的想法吧。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// 每日一句：内置语录按日期轮换（assets/quotes.json），可关闭。
/// 未实现：用户自定义语录（第四阶段）。
class _DailyQuote extends StatelessWidget {
  const _DailyQuote();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: DailyQuoteLoader.loadForToday(),
      builder: (context, snapshot) {
        final quote = snapshot.data ?? '';
        if (quote.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
            '“$quote”',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontStyle: FontStyle.italic,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
        );
      },
    );
  }
}
