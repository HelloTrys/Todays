import 'package:flutter_test/flutter_test.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/domain/repositories/repositories.dart';

/// 内存版心情仓储：用于验证心情业务规则，不依赖数据库。
class FakeMoodRepository implements MoodRepository {
  final Map<String, DailyMood> _moods = {};

  @override
  Future<DailyMood?> getMoodByDate(DateTime date) async =>
      _moods[DateUtils2.dateKey(date)];

  @override
  Future<List<DailyMood>> getMoodsInRange(
          DateTime start, DateTime end) async =>
      _moods.values
          .where((m) =>
              !m.date.isBefore(DateUtils2.dayOnly(start)) &&
              !m.date.isAfter(DateUtils2.dayOnly(end)))
          .toList();

  @override
  Future<void> setMood(DateTime date, String moodTypeId,
      {String? note}) async {
    final day = DateUtils2.dayOnly(date);
    _moods[DateUtils2.dateKey(day)] = DailyMood(
      id: _moods.length + 1,
      date: day,
      moodTypeId: moodTypeId,
      note: note,
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<bool> setMoodIfAbsent(DateTime date, String moodTypeId) async {
    if (_moods.containsKey(DateUtils2.dateKey(date))) return false;
    await setMood(date, moodTypeId);
    return true;
  }

  @override
  Future<void> deleteMood(DateTime date) async {
    _moods.remove(DateUtils2.dateKey(date));
  }

  @override
  Future<List<MoodType>> getMoodTypes() async => [];

  @override
  Future<void> addCustomMoodType(MoodType moodType) async {}

  @override
  Future<void> deleteCustomMoodType(String id) async {}
}

/// 内存版日记仓储（仅实现本测试用到的部分）。
class FakeDiaryRepository implements DiaryRepository {
  final List<DiaryEntry> _entries = [];
  int _nextId = 1;

  @override
  Future<List<DiaryEntry>> getEntriesByDate(DateTime date) async {
    final day = DateUtils2.dayOnly(date);
    return _entries
        .where((e) => DateUtils2.isSameDay(e.entryDate, day))
        .toList();
  }

  @override
  Future<List<DiaryEntry>> getEntriesInRange(
          DateTime start, DateTime end) async =>
      _entries
          .where((e) =>
              !e.entryDate.isBefore(DateUtils2.dayOnly(start)) &&
              !e.entryDate.isAfter(DateUtils2.dayOnly(end)))
          .toList();

  @override
  Future<DiaryEntry?> getEntryById(int id) async =>
      _entries.where((e) => e.id == id).firstOrNull;

  @override
  Future<int> createEntry({
    required String title,
    required String content,
    required DateTime entryDate,
    List<String> tags = const [],
    List<String> imagePaths = const [],
  }) async {
    final now = DateTime.now();
    final entry = DiaryEntry(
      id: _nextId++,
      title: title,
      content: content,
      entryDate: DateUtils2.dayOnly(entryDate),
      createdAt: now,
      updatedAt: now,
      tags: tags,
      imagePaths: imagePaths,
    );
    _entries.add(entry);
    return entry.id;
  }

  @override
  Future<void> updateEntry(DiaryEntry entry) async {
    final index = _entries.indexWhere((e) => e.id == entry.id);
    if (index >= 0) _entries[index] = entry;
  }

  @override
  Future<void> deleteEntry(int id) async {
    _entries.removeWhere((e) => e.id == id);
  }

  @override
  Future<void> deleteEntriesByDate(DateTime date) async {
    final day = DateUtils2.dayOnly(date);
    _entries.removeWhere((e) => DateUtils2.isSameDay(e.entryDate, day));
  }

  @override
  Future<int> countEntries() async => _entries.length;

  @override
  Future<List<DiaryEntry>> searchEntries({
    String? keyword,
    List<String>? tagNames,
    String? moodTypeId,
    DateTime? start,
    DateTime? end,
  }) async {
    var result = _entries;
    if (keyword != null && keyword.isNotEmpty) {
      result = result
          .where((e) =>
              e.title.contains(keyword) || e.content.contains(keyword))
          .toList();
    }
    if (tagNames != null && tagNames.isNotEmpty) {
      result = result
          .where((e) => tagNames.every((t) => e.tags.contains(t)))
          .toList();
    }
    return result;
  }
}

void main() {
  group('每日心情业务规则（需求文档 §六）', () {
    late FakeMoodRepository moods;
    late FakeDiaryRepository diaries;

    setUp(() {
      moods = FakeMoodRepository();
      diaries = FakeDiaryRepository();
    });

    test('每天只能有一个主要心情：重复设置会覆盖同一天的记录', () async {
      final day = DateTime(2026, 12, 6);
      await moods.setMood(day, 'happy');
      await moods.setMood(day, 'calm');
      final mood = await moods.getMoodByDate(day);
      expect(mood?.moodTypeId, 'calm');
      final all = await moods.getMoodsInRange(day, day);
      expect(all.length, 1);
    });

    test('setMoodIfAbsent：当天已有心情时不覆盖，返回 false', () async {
      final day = DateTime(2026, 12, 6);
      await moods.setMood(day, 'happy');
      final changed = await moods.setMoodIfAbsent(day, 'sad');
      expect(changed, isFalse);
      expect((await moods.getMoodByDate(day))?.moodTypeId, 'happy');
    });

    test('setMoodIfAbsent：当天无心情时写入，返回 true', () async {
      final day = DateTime(2026, 12, 6);
      final changed = await moods.setMoodIfAbsent(day, 'happy');
      expect(changed, isTrue);
      expect((await moods.getMoodByDate(day))?.moodTypeId, 'happy');
    });

    test('同一天可以写多篇日记，互不干扰', () async {
      final day = DateTime(2026, 12, 6);
      await diaries.createEntry(
          title: '上午', content: '跑步', entryDate: day);
      await diaries.createEntry(
          title: '晚上', content: '看书', entryDate: day);
      final entries = await diaries.getEntriesByDate(day);
      expect(entries.length, 2);
      expect(entries.map((e) => e.title), ['上午', '晚上']);
    });

    test('删除单篇日记不影响当天其他日记', () async {
      final day = DateTime(2026, 12, 6);
      final id1 = await diaries.createEntry(
          title: '第一篇', content: 'a', entryDate: day);
      await diaries.createEntry(title: '第二篇', content: 'b', entryDate: day);
      await diaries.deleteEntry(id1);
      final entries = await diaries.getEntriesByDate(day);
      expect(entries.length, 1);
      expect(entries.first.title, '第二篇');
    });

    test('删除当天全部日记后，心情记录仍然保留', () async {
      final day = DateTime(2026, 12, 6);
      await moods.setMood(day, 'happy');
      await diaries.createEntry(title: 'x', content: 'y', entryDate: day);
      await diaries.deleteEntriesByDate(day);
      expect(await diaries.getEntriesByDate(day), isEmpty);
      expect((await moods.getMoodByDate(day))?.moodTypeId, 'happy');
    });
  });
}
