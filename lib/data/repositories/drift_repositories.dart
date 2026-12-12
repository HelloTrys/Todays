import 'dart:io';

import 'package:drift/drift.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/data/database/app_database.dart' as db;
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/l10n/app_strings.dart';

/// 把 Drift 行对象展开为领域实体（含标签名与图片路径）。
Future<DiaryEntry> _expand(db.AppDatabase database, db.DiaryEntry row) async {
  final links = await database.diaryDao.tagsOfEntry(row.id);
  final tagNames = <String>[];
  for (final link in links) {
    final tag = await (database.select(database.diaryTags)
          ..where((t) => t.id.equals(link.tagId)))
        .getSingleOrNull();
    if (tag != null) tagNames.add(tag.name);
  }
  final images = await database.diaryDao.imagesOfEntry(row.id);
  return DiaryEntry(
    id: row.id,
    title: row.title,
    content: row.content,
    entryDate: row.entryDate,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
    tags: tagNames,
    imagePaths: images.map((i) => i.path).toList(),
  );
}

class DriftDiaryRepository implements DiaryRepository {
  DriftDiaryRepository(this._database);
  final db.AppDatabase _database;

  @override
  Future<List<DiaryEntry>> getEntriesByDate(DateTime date) async {
    final rows = await _database.diaryDao.entriesByDate(date);
    return Future.wait(rows.map((r) => _expand(_database, r)));
  }

  @override
  Future<List<DiaryEntry>> getEntriesInRange(
      DateTime start, DateTime end) async {
    final rows = await _database.diaryDao.entriesInRange(start, end);
    return Future.wait(rows.map((r) => _expand(_database, r)));
  }

  @override
  Future<DiaryEntry?> getEntryById(int id) async {
    final row = await (_database.select(_database.diaryEntries)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (row == null) return null;
    return _expand(_database, row);
  }

  @override
  Future<int> createEntry({
    required String title,
    required String content,
    required DateTime entryDate,
    List<String> tags = const [],
    List<String> imagePaths = const [],
  }) async {
    final now = DateTime.now();
    final id = await _database.diaryDao.insertEntry(
      db.DiaryEntriesCompanion.insert(
        title: Value(title),
        content: Value(content),
        entryDate: DateUtils2.dayOnly(entryDate),
        createdAt: now,
        updatedAt: now,
      ),
    );
    final tagIds = <int>[];
    for (final name in tags) {
      tagIds.add(await _database.diaryDao.insertTagIfAbsent(name));
    }
    await _database.diaryDao.setEntryTags(id, tagIds);
    await _database.diaryDao.setEntryImages(id, imagePaths);
    return id;
  }

  @override
  Future<void> updateEntry(DiaryEntry entry) async {
    await _database.diaryDao.updateEntry(
      db.DiaryEntriesCompanion(
        id: Value(entry.id),
        title: Value(entry.title),
        content: Value(entry.content),
        entryDate: Value(DateUtils2.dayOnly(entry.entryDate)),
        // replace() 要求全部非空列都在场：之前没传 createdAt，
        // 编辑任何一篇日记都会抛 InvalidDataException、保存失败。
        createdAt: Value(entry.createdAt),
        updatedAt: Value(DateTime.now()),
      ),
    );
    final tagIds = <int>[];
    for (final name in entry.tags) {
      tagIds.add(await _database.diaryDao.insertTagIfAbsent(name));
    }
    await _database.diaryDao.setEntryTags(entry.id, tagIds);
    await _database.diaryDao.setEntryImages(entry.id, entry.imagePaths);
  }

  @override
  Future<void> deleteEntry(int id) async {
    // 先删图片文件，再删数据库记录（外键级联删关联）。
    final images = await _database.diaryDao.imagesOfEntry(id);
    await _database.diaryDao.deleteEntry(id);
    for (final image in images) {
      final file = File(image.path);
      if (await file.exists()) {
        await file.delete().catchError((_) => file);
      }
    }
  }

  @override
  Future<void> deleteEntriesByDate(DateTime date) async {
    final entries = await getEntriesByDate(date);
    for (final entry in entries) {
      await deleteEntry(entry.id);
    }
    // 注意：不删除当天心情（业务规则，见 MoodRepository）。
  }

  @override
  Future<int> countEntries() => _database.diaryDao.countEntries();

  @override
  Future<List<DiaryEntry>> searchEntries({
    String? keyword,
    List<String>? tagNames,
    String? moodTypeId,
    DateTime? start,
    DateTime? end,
  }) async {
    var rows = <db.DiaryEntry>[];
    if (keyword != null && keyword.trim().isNotEmpty) {
      rows = await _database.diaryDao.search(keyword.trim());
    } else {
      final s = start ?? DateTime(2000);
      final e = end ?? DateTime(2100);
      rows = await _database.diaryDao.entriesInRange(s, e);
    }
    var entries = await Future.wait(rows.map((r) => _expand(_database, r)));
    // 日期范围：关键词搜索走的是全文 search（不过日期），这里统一再按
    // 日期过滤一次；无关键词时 entriesInRange 已过滤过，再滤一次结果相同。
    if (start != null || end != null) {
      final s = start != null ? DateUtils2.dayOnly(start) : DateTime(2000);
      final e = end != null ? DateUtils2.dayOnly(end) : DateTime(2100);
      entries = entries
          .where((en) =>
              !DateUtils2.dayOnly(en.entryDate).isBefore(s) &&
              !DateUtils2.dayOnly(en.entryDate).isAfter(e))
          .toList();
    }
    if (tagNames != null && tagNames.isNotEmpty) {
      entries = entries
          .where((e) => tagNames.every((t) => e.tags.contains(t)))
          .toList();
    }
    if (moodTypeId != null) {
      // 按心情过滤：取该心情覆盖的日期集合再过滤。
      final moods = await _database.moodDao
          .moodsInRange(start ?? DateTime(2000), end ?? DateTime(2100));
      final dates = moods
          .where((m) => m.moodTypeId == moodTypeId)
          .map((m) => DateUtils2.dayOnly(m.date))
          .toSet();
      entries = entries
          .where((e) => dates.contains(DateUtils2.dayOnly(e.entryDate)))
          .toList();
    }
    return entries;
  }
}

class DriftMoodRepository implements MoodRepository {
  DriftMoodRepository(this._database);
  final db.AppDatabase _database;

  @override
  Future<DailyMood?> getMoodByDate(DateTime date) async {
    final row = await _database.moodDao.moodByDate(date);
    if (row == null) return null;
    return DailyMood(
      id: row.id,
      date: row.date,
      moodTypeId: row.moodTypeId,
      note: row.note,
      updatedAt: row.updatedAt,
    );
  }

  @override
  Future<List<DailyMood>> getMoodsInRange(DateTime start, DateTime end) async {
    final rows = await _database.moodDao.moodsInRange(start, end);
    return rows
        .map((r) => DailyMood(
              id: r.id,
              date: r.date,
              moodTypeId: r.moodTypeId,
              note: r.note,
              updatedAt: r.updatedAt,
            ))
        .toList();
  }

  @override
  Future<void> setMood(DateTime date, String moodTypeId, {String? note}) async {
    await _database.moodDao.upsertMood(
      db.DailyMoodsCompanion.insert(
        date: DateUtils2.dayOnly(date),
        moodTypeId: moodTypeId,
        note: Value(note),
        updatedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<bool> setMoodIfAbsent(DateTime date, String moodTypeId) async {
    final existing = await getMoodByDate(date);
    if (existing != null) return false;
    await setMood(date, moodTypeId);
    return true;
  }

  @override
  Future<void> deleteMood(DateTime date) => _database.moodDao.deleteMood(date);

  @override
  Future<List<MoodType>> getMoodTypes() async {
    final rows = await _database.moodDao.allMoodTypes();
    return rows
        .map((r) => MoodType(
              id: r.id,
              name: r.name,
              colorValue: r.colorValue,
              iconName: r.iconName,
              isCustom: r.isCustom,
            ))
        .toList();
  }

  @override
  Future<void> addCustomMoodType(MoodType moodType) =>
      _database.moodDao.insertMoodType(
        db.MoodTypesCompanion.insert(
          id: moodType.id,
          name: moodType.name,
          colorValue: moodType.colorValue,
          iconName: moodType.iconName,
          isCustom: const Value(true),
        ),
      );

  @override
  Future<void> deleteCustomMoodType(String id) async {
    final inUse = await (_database.select(_database.dailyMoods)
          ..where((t) => t.moodTypeId.equals(id)))
        .get();
    if (inUse.isNotEmpty) {
      throw StateError(AppStrings.current.moodInUseCannotDelete);
    }
    await _database.moodDao.deleteMoodType(id);
  }
}

class DriftTagRepository implements TagRepository {
  DriftTagRepository(this._database);
  final db.AppDatabase _database;

  @override
  Future<List<Tag>> getAllTags() async {
    final rows = await _database.diaryDao.allTags();
    return rows
        .map((r) => Tag(id: r.id, name: r.name, createdAt: r.createdAt))
        .toList();
  }

  @override
  Future<Tag> getOrCreateTag(String name) async {
    final id = await _database.diaryDao.insertTagIfAbsent(name);
    final row = await (_database.select(_database.diaryTags)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return Tag(id: row.id, name: row.name, createdAt: row.createdAt);
  }

  @override
  Future<void> renameTag(int id, String newName) =>
      _database.tagDao.renameTag(id, newName);

  @override
  Future<void> deleteTag(int id) => _database.tagDao.deleteTag(id);
}

class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this._database);
  final db.AppDatabase _database;

  @override
  Future<String?> get(String key) => _database.settingsDao.getValue(key);

  @override
  Future<void> set(String key, String value) =>
      _database.settingsDao.setValue(key, value);

  @override
  Future<void> delete(String key) => _database.settingsDao.deleteValue(key);
}

class DriftCapsuleRepository implements CapsuleRepository {
  DriftCapsuleRepository(this._database);
  final db.AppDatabase _database;

  @override
  Future<List<TimeCapsule>> getAllCapsules() async {
    final rows = await _database.capsuleDao.allCapsules();
    return rows
        .map((r) => TimeCapsule(
              id: r.id,
              title: r.title,
              content: r.content,
              openDate: r.openDate,
              createdAt: r.createdAt,
              isOpened: r.isOpened,
            ))
        .toList();
  }

  @override
  Future<int> createCapsule(
      {required String title,
      required String content,
      required DateTime openDate}) {
    return _database.capsuleDao.insertCapsule(
      db.TimeCapsulesCompanion.insert(
        title: Value(title),
        content: content,
        openDate: DateUtils2.dayOnly(openDate),
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> markOpened(int id) => _database.capsuleDao.markOpened(id);

  @override
  Future<void> deleteCapsule(int id) => _database.capsuleDao.deleteCapsule(id);
}
