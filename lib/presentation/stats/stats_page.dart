import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/theme/motion.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/l10n/app_strings.dart';

/// 心情统计页：本周/本月/年度分布、最常心情、连续记录天数、日记总数。
/// 年度心情图：365 天颜色矩阵，点击日期查看当日日记（跳回首页并选中该日）。
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> {
  /// 导航栏玻璃开关：ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  /// 统计 Future 只在进入页面时查一次：之前直接写在 FutureBuilder 的
  /// future 参数里，每次 rebuild 都会重新创建 Future、重复查库。
  late final Future<_Stats> _statsFuture;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _statsFuture = _loadStats(
      ref.read(diaryRepositoryProvider),
      ref.read(moodRepositoryProvider),
      now.year,
    );
  }

  @override
  void dispose() {
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final now = DateTime.now();
    final year = now.year;
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(s.moodStats),
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
      ),
      body: FutureBuilder<_Stats>(
        future: _statsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const StatsSkeleton();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(child: Text(s.statsLoadFailed(snapshot.error ?? '')));
          }
          final stats = snapshot.data!;
          return ListView(
            controller: _glass.controller,
            padding: AppTheme.pagePadding(context),
            children: [
              _summaryRow(context, stats),
              const SizedBox(height: 20),
              Text(s.yearMoodDistribution(year),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...stats.yearCounts.entries.map((e) {
                final def = Moods.byId(e.key);
                final total = stats.yearTotal == 0 ? 1 : stats.yearTotal;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                          width: 56,
                          child: Text(def == null ? e.key : s.moodName(e.key))),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: e.value / total,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          color: def?.color,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // 天数定宽右对齐：位数不同时进度条右缘仍在同一基线上。
                      SizedBox(
                        width: 48,
                        child: Text(s.daysCount(e.value),
                            textAlign: TextAlign.right),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 20),
              Text(s.annualMoodMap,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              // 年度心情图：整张纯色面板。
              PlainCard(
                padding: const EdgeInsets.all(12),
                child: _YearGrid(
                  year: year,
                  moods: stats.yearMoods,
                  onDateTap: (date) {
                    ref.read(selectedDateProvider.notifier).state = date;
                    ref.read(visibleMonthProvider.notifier).state =
                        DateTime(date.year, date.month, 1);
                    Navigator.of(context).pop();
                  },
                ),
              ),
              const SizedBox(height: 8),
              Text(s.annualMoodMapHint,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }

  Future<_Stats> _loadStats(
      DiaryRepository diaryRepo, MoodRepository moodRepo, int year) async {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final monthStart = DateTime(year, now.month, 1);
    final yearStart = DateTime(year, 1, 1);
    final yearEnd = DateTime(year, 12, 31);
    final weekMoods = await moodRepo.getMoodsInRange(weekStart, now);
    final monthMoods = await moodRepo.getMoodsInRange(monthStart, now);
    final yearMoods = await moodRepo.getMoodsInRange(yearStart, yearEnd);
    final totalEntries = await diaryRepo.countEntries();
    final counts = <String, int>{};
    for (final m in yearMoods) {
      counts[m.moodTypeId] = (counts[m.moodTypeId] ?? 0) + 1;
    }
    String? topMood;
    var topCount = 0;
    counts.forEach((k, v) {
      if (v > topCount) {
        topCount = v;
        topMood = k;
      }
    });
    final streak = _streak(yearMoods);
    return _Stats(
      weekCounts: _count(weekMoods),
      monthCounts: _count(monthMoods),
      yearCounts: counts,
      yearTotal: yearMoods.length,
      yearMoods: {for (final m in yearMoods) DateUtils2.dayOnly(m.date): m},
      topMoodId: topMood,
      streakDays: streak,
      totalEntries: totalEntries,
    );
  }

  Map<String, int> _count(List<DailyMood> moods) {
    final counts = <String, int>{};
    for (final m in moods) {
      counts[m.moodTypeId] = (counts[m.moodTypeId] ?? 0) + 1;
    }
    return counts;
  }

  /// 连续记录天数：从今天往前数，有心情或日记的连续天数。
  /// 简化实现：按心情记录连续天数计算（日记无心情的日子不计入）。
  int _streak(List<DailyMood> yearMoods) {
    final dates = yearMoods.map((m) => DateUtils2.dayOnly(m.date)).toSet();
    var day = DateUtils2.dayOnly(DateTime.now());
    var streak = 0;
    if (!dates.contains(day)) {
      day = day.subtract(const Duration(days: 1));
    }
    while (dates.contains(day)) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Widget _summaryRow(BuildContext context, _Stats stats) {
    final s = AppStrings.of(context);
    final topMoodId = stats.topMoodId;
    return Row(
      children: [
        _statCard(context, s.streak, s.daysCount(stats.streakDays)),
        const SizedBox(width: 12),
        _statCard(context, s.totalEntries, s.entriesCount(stats.totalEntries)),
        const SizedBox(width: 12),
        _statCard(
            context,
            s.topMood,
            topMoodId == null
                ? '—'
                : (Moods.byId(topMoodId) == null
                    ? topMoodId
                    : s.moodName(topMoodId))),
      ],
    );
  }

  Widget _statCard(BuildContext context, String label, String value) {
    return Expanded(
      child: PlainCard(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Text(value, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _Stats {
  _Stats({
    required this.weekCounts,
    required this.monthCounts,
    required this.yearCounts,
    required this.yearTotal,
    required this.yearMoods,
    required this.topMoodId,
    required this.streakDays,
    required this.totalEntries,
  });
  final Map<String, int> weekCounts;
  final Map<String, int> monthCounts;
  final Map<String, int> yearCounts;
  final int yearTotal;
  final Map<DateTime, DailyMood> yearMoods;
  final String? topMoodId;
  final int streakDays;
  final int totalEntries;
}

/// 年度心情图：每一天一个小方格，按心情着色。
class _YearGrid extends StatelessWidget {
  const _YearGrid({
    required this.year,
    required this.moods,
    required this.onDateTap,
  });

  final int year;
  final Map<DateTime, DailyMood> moods;
  final ValueChanged<DateTime> onDateTap;

  @override
  Widget build(BuildContext context) {
    final start = DateTime(year, 1, 1);
    final totalDays = DateTime(year + 1, 1, 1).difference(start).inDays;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 26,
        mainAxisSpacing: 3,
        crossAxisSpacing: 3,
      ),
      itemCount: totalDays,
      itemBuilder: (context, index) {
        final date = start.add(Duration(days: index));
        final mood = moods[DateUtils2.dayOnly(date)];
        final def = mood == null ? null : Moods.byId(mood.moodTypeId);
        return GestureDetector(
          onTap: () => onDateTap(date),
          child: Container(
            decoration: BoxDecoration(
              color: def?.color ??
                  Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      },
    );
  }
}
