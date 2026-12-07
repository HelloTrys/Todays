import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/data/database/app_database.dart'
    hide DiaryEntry, DailyMood, MoodType;
import 'package:todays/data/repositories/drift_repositories.dart';
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/domain/repositories/repositories.dart';

/// 数据库单例（main.dart 中以真实数据库覆盖；测试可覆盖为内存库）。
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('appDatabaseProvider 必须在 main.dart 中覆盖');
});

final diaryRepositoryProvider = Provider<DiaryRepository>((ref) {
  return DriftDiaryRepository(ref.watch(appDatabaseProvider));
});

final moodRepositoryProvider = Provider<MoodRepository>((ref) {
  return DriftMoodRepository(ref.watch(appDatabaseProvider));
});

final tagRepositoryProvider = Provider<TagRepository>((ref) {
  return DriftTagRepository(ref.watch(appDatabaseProvider));
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return DriftSettingsRepository(ref.watch(appDatabaseProvider));
});

final capsuleRepositoryProvider = Provider<CapsuleRepository>((ref) {
  return DriftCapsuleRepository(ref.watch(appDatabaseProvider));
});

/// 首页当前选中日期（默认今天）。
final selectedDateProvider = StateProvider<DateTime>((ref) {
  return DateUtils2.dayOnly(DateTime.now());
});

/// 首页当前展示月份（默认本月）。
final visibleMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, 1);
});

/// 某月全部心情（日历着色用），按月份刷新。
final monthMoodsProvider =
    FutureProvider.family<Map<DateTime, DailyMood>, DateTime>(
        (ref, month) async {
  final repo = ref.watch(moodRepositoryProvider);
  final start = DateTime(month.year, month.month, 1);
  final end = DateTime(month.year, month.month, DateUtils2.daysInMonth(month));
  final moods = await repo.getMoodsInRange(start, end);
  return {for (final m in moods) DateUtils2.dayOnly(m.date): m};
});

/// 某月有日记的日期集合（日历小圆点用）。
final monthEntryDatesProvider =
    FutureProvider.family<Set<DateTime>, DateTime>((ref, month) async {
  final repo = ref.watch(diaryRepositoryProvider);
  final start = DateTime(month.year, month.month, 1);
  final end = DateTime(month.year, month.month, DateUtils2.daysInMonth(month));
  final entries = await repo.getEntriesInRange(start, end);
  return entries.map((e) => DateUtils2.dayOnly(e.entryDate)).toSet();
});

/// 选中日期的全部日记。
final entriesForSelectedDateProvider =
    FutureProvider<List<DiaryEntry>>((ref) async {
  final repo = ref.watch(diaryRepositoryProvider);
  final date = ref.watch(selectedDateProvider);
  return repo.getEntriesByDate(date);
});

/// 按 id 直查单篇日记（详情页用，不依赖首页选中日期）。
final entryByIdProvider =
    FutureProvider.family<DiaryEntry?, int>((ref, id) async {
  final repo = ref.watch(diaryRepositoryProvider);
  return repo.getEntryById(id);
});

/// 选中日期的主要心情。
final moodForSelectedDateProvider = FutureProvider<DailyMood?>((ref) async {
  final repo = ref.watch(moodRepositoryProvider);
  final date = ref.watch(selectedDateProvider);
  return repo.getMoodByDate(date);
});

/// 全部心情类型（预设 + 自定义）。
final moodTypesProvider = FutureProvider<List<MoodType>>((ref) async {
  final repo = ref.watch(moodRepositoryProvider);
  return repo.getMoodTypes();
});

/// 全部标签。
final allTagsProvider = FutureProvider<List<Tag>>((ref) async {
  final repo = ref.watch(tagRepositoryProvider);
  return repo.getAllTags();
});

/// 刷新首页相关 providers（保存/删除后调用）。
void refreshHome(WidgetRef ref) {
  ref.invalidate(monthMoodsProvider);
  ref.invalidate(monthEntryDatesProvider);
  ref.invalidate(entriesForSelectedDateProvider);
  ref.invalidate(moodForSelectedDateProvider);
}
