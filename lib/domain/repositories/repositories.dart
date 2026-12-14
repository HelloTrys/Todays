import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/domain/entities/mood_and_more.dart';

/// 日记仓储接口（domain 层抽象，data 层实现）。
abstract class DiaryRepository {
  /// 按记录日期取当天全部日记（按创建时间升序）。
  Future<List<DiaryEntry>> getEntriesByDate(DateTime date);

  /// 按日期范围取日记（起止均为当日 00:00，含起止日）。
  Future<List<DiaryEntry>> getEntriesInRange(DateTime start, DateTime end);

  /// 取单篇日记（含标签与图片）。
  Future<DiaryEntry?> getEntryById(int id);

  /// 新增日记，返回新 id。标签与图片随同写入（同一事务）。
  Future<int> createEntry({
    required String title,
    required String content,
    required DateTime entryDate,
    List<String> tags = const [],
    List<String> imagePaths = const [],
  });

  /// 更新日记（标题/正文/日期/标签/图片）。
  Future<void> updateEntry(DiaryEntry entry);

  /// 删除单篇日记。只删该篇及其关联（标签关联、图片记录与图片文件），
  /// 不删除当天其他日记，也不删除当天心情。
  Future<void> deleteEntry(int id);

  /// 删除某天全部日记。心情记录保留。
  Future<void> deleteEntriesByDate(DateTime date);

  /// 日记总数。
  Future<int> countEntries();

  /// 搜索：标题/正文关键词，可选按标签、心情、日期范围过滤。
  Future<List<DiaryEntry>> searchEntries({
    String? keyword,
    List<String>? tagNames,
    String? moodTypeId,
    DateTime? start,
    DateTime? end,
  });
}

/// 每日心情仓储接口。
abstract class MoodRepository {
  /// 取某日主要心情（无则 null）。
  Future<DailyMood?> getMoodByDate(DateTime date);

  /// 取日期范围内的心情（按日期升序）。
  Future<List<DailyMood>> getMoodsInRange(DateTime start, DateTime end);

  /// 设置当日主要心情。
  ///
  /// 规则：当天已有心情时，本方法由用户主动修改调用；
  /// 新增日记流程不得调用本方法自动覆盖（见 [setMoodIfAbsent]）。
  Future<void> setMood(DateTime date, String moodTypeId, {String? note});

  /// 仅当当天尚未设置心情时才写入；已有心情时不做任何事，返回 false。
  Future<bool> setMoodIfAbsent(DateTime date, String moodTypeId);

  /// 删除当日心情（需用户主动操作）。
  Future<void> deleteMood(DateTime date);

  /// 全部心情类型（预设 + 自定义）。
  Future<List<MoodType>> getMoodTypes();

  /// 新增自定义心情类型。
  Future<void> addCustomMoodType(MoodType moodType);

  /// 删除自定义心情类型（预设类型不可删；已有心情引用该类型时拒绝删除）。
  Future<void> deleteCustomMoodType(String id);
}

/// 标签仓储接口。
abstract class TagRepository {
  Future<List<Tag>> getAllTags();
  Future<Tag> getOrCreateTag(String name);
  Future<void> renameTag(int id, String newName);
  Future<void> deleteTag(int id);
}

/// 设置仓储接口（app_settings 键值表）。
abstract class SettingsRepository {
  Future<String?> get(String key);
  Future<void> set(String key, String value);
  Future<void> delete(String key);
}

/// 时光胶囊仓储接口。
abstract class CapsuleRepository {
  Future<List<TimeCapsule>> getAllCapsules();
  Future<int> createCapsule(
      {required String title,
      required String content,
      required DateTime openDate});
  Future<void> markOpened(int id);
  Future<void> deleteCapsule(int id);
}
