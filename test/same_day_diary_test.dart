import 'dart:ffi';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:todays/data/database/app_database.dart';
import 'package:todays/data/repositories/drift_repositories.dart';

/// 同一天多篇日记回归测试。
///
/// 根因：MoodDao.upsertMood 用 insertOnConflictUpdate，生成的 ON CONFLICT
/// 只针对主键 id，而 DailyMoods 的唯一约束在 date 列上。编辑器打开第二篇
/// 日记时会预选当天已有心情，保存时复写心情即报
/// UNIQUE constraint failed: daily_moods.date，且 _save 没有 catch，
/// 页面静默停在原地，看起来就是“第二篇保存不了”。
void main() {
  setUpAll(() {
    // 测试环境没有 libsqlite3.so 开发版符号链接时，直接用系统库。
    open.overrideForAll(() {
      try {
        return DynamicLibrary.open('libsqlite3.so');
      } on ArgumentError {
        return DynamicLibrary.open(
            '/usr/lib/x86_64-linux-gnu/libsqlite3.so.0');
      }
    });
  });

  late AppDatabase db;
  late DriftDiaryRepository diaryRepo;
  late DriftMoodRepository moodRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    diaryRepo = DriftDiaryRepository(db);
    moodRepo = DriftMoodRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('同一天连续保存两篇日记，两篇都入库且内容互不覆盖', () async {
    final day = DateTime(2026, 12, 10);
    final id1 = await diaryRepo.createEntry(
      title: '第一篇',
      content: '第一篇内容',
      entryDate: day,
      tags: ['生活'],
    );
    final id2 = await diaryRepo.createEntry(
      title: '第二篇',
      content: '第二篇内容',
      entryDate: day,
      tags: ['生活', '随想'],
    );
    expect(id1, isNot(id2));

    final entries = await diaryRepo.getEntriesByDate(day);
    expect(entries.length, 2);
    final first = entries.firstWhere((e) => e.id == id1);
    final second = entries.firstWhere((e) => e.id == id2);
    expect(first.title, '第一篇');
    expect(first.content, '第一篇内容');
    expect(second.title, '第二篇');
    expect(second.content, '第二篇内容');
  });

  test('模拟编辑器流程：第一篇选心情 → 第二篇保存复写心情，不抛错', () async {
    final day = DateTime(2026, 12, 10);
    // 第一篇：新建 + 选心情。
    await diaryRepo.createEntry(
      title: '第一篇',
      content: '第一篇内容',
      entryDate: day,
    );
    await moodRepo.setMood(day, 'happy');
    // 第二篇：编辑器会预选当天已有心情，保存时再次 setMood。
    await diaryRepo.createEntry(
      title: '第二篇',
      content: '第二篇内容',
      entryDate: day,
    );
    await moodRepo.setMood(day, 'calm');

    final entries = await diaryRepo.getEntriesByDate(day);
    expect(entries.length, 2);
    // 心情仍一天一个，且被更新为最新的选择。
    final mood = await moodRepo.getMoodByDate(day);
    expect(mood, isNotNull);
    expect(mood!.moodTypeId, 'calm');
    final moods = await moodRepo.getMoodsInRange(day, day);
    expect(moods.length, 1);
  });

  test('同一天两次 setMood：更新同一行，不新增', () async {
    final day = DateTime(2026, 12, 10);
    await moodRepo.setMood(day, 'happy');
    await moodRepo.setMood(day, 'tired');
    final moods = await moodRepo.getMoodsInRange(day, day);
    expect(moods.length, 1);
    expect(moods.single.moodTypeId, 'tired');
  });
}
