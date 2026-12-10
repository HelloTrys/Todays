import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:todays/data/database/app_database.dart'
    hide DiaryEntry, DailyMood, MoodType;
import 'package:todays/data/repositories/drift_repositories.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/infrastructure/backup/backup_service.dart';

/// 仓储层回归测试（真实内存数据库）：搜索组合过滤、日记增删改、
/// 标签、心情类型、时光胶囊、设置键值、备份恢复。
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
  late DriftTagRepository tagRepo;
  late DriftSettingsRepository settingsRepo;
  late DriftCapsuleRepository capsuleRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    diaryRepo = DriftDiaryRepository(db);
    moodRepo = DriftMoodRepository(db);
    tagRepo = DriftTagRepository(db);
    settingsRepo = DriftSettingsRepository(db);
    capsuleRepo = DriftCapsuleRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('搜索组合过滤', () {
    test('关键词 + 日期范围：只返回范围内命中的日记', () async {
      await diaryRepo.createEntry(
          title: '跑步', content: '晨跑五公里', entryDate: DateTime(2026, 12, 1));
      await diaryRepo.createEntry(
          title: '跑步', content: '夜跑三公里', entryDate: DateTime(2026, 12, 10));
      await diaryRepo.createEntry(
          title: '看书', content: '读完一章', entryDate: DateTime(2026, 12, 10));

      final results = await diaryRepo.searchEntries(
        keyword: '跑步',
        start: DateTime(2026, 12, 5),
        end: DateTime(2026, 12, 31),
      );
      expect(results.length, 1);
      expect(results.single.content, '夜跑三公里');
    });

    test('关键词只搜标题或正文，不命中其他篇', () async {
      await diaryRepo.createEntry(
          title: '早餐', content: '吃了包子', entryDate: DateTime(2026, 12, 2));
      await diaryRepo.createEntry(
          title: '午餐', content: '吃了面条', entryDate: DateTime(2026, 12, 2));

      final results = await diaryRepo.searchEntries(keyword: '包子');
      expect(results.length, 1);
      expect(results.single.title, '早餐');
    });

    test('关键词 + 标签：两个条件同时满足才返回', () async {
      await diaryRepo.createEntry(
          title: '学习',
          content: '背单词',
          entryDate: DateTime(2026, 12, 3),
          tags: ['学习']);
      await diaryRepo.createEntry(
          title: '学习',
          content: '背单词',
          entryDate: DateTime(2026, 12, 4),
          tags: ['生活']);

      final results = await diaryRepo.searchEntries(
        keyword: '背单词',
        tagNames: ['学习'],
      );
      expect(results.length, 1);
      expect(results.single.entryDate.day, 3);
    });

    test('按心情过滤：只返回该心情日期的日记', () async {
      final day = DateTime(2026, 12, 6);
      await diaryRepo.createEntry(
          title: '开心的一天', content: 'a', entryDate: day);
      await diaryRepo.createEntry(
          title: '平常的一天', content: 'b', entryDate: DateTime(2026, 12, 7));
      await moodRepo.setMood(day, 'happy');

      final results =
          await diaryRepo.searchEntries(moodTypeId: 'happy');
      expect(results.length, 1);
      expect(results.single.title, '开心的一天');
    });
  });

  group('日记增删改', () {
    test('更新标题/正文/标签后读回一致', () async {
      final id = await diaryRepo.createEntry(
          title: '旧标题',
          content: '旧内容',
          entryDate: DateTime(2026, 12, 6),
          tags: ['生活']);
      final entry = await diaryRepo.getEntryById(id);
      await diaryRepo.updateEntry(entry!.copyWith(
        title: '新标题',
        content: '新内容',
        tags: ['学习', '成长'],
      ));

      final updated = await diaryRepo.getEntryById(id);
      expect(updated!.title, '新标题');
      expect(updated.content, '新内容');
      expect(updated.tags, ['学习', '成长']);
    });

    test('删除单篇后按 id 查不到，当天其他篇还在', () async {
      final day = DateTime(2026, 12, 6);
      final id1 = await diaryRepo.createEntry(
          title: '第一篇', content: 'a', entryDate: day);
      await diaryRepo.createEntry(title: '第二篇', content: 'b', entryDate: day);
      await diaryRepo.deleteEntry(id1);

      expect(await diaryRepo.getEntryById(id1), isNull);
      expect((await diaryRepo.getEntriesByDate(day)).length, 1);
      expect(await diaryRepo.countEntries(), 1);
    });

    test('按日期范围取日记：含首尾两天', () async {
      await diaryRepo.createEntry(
          title: 'd1', content: 'a', entryDate: DateTime(2026, 12, 1));
      await diaryRepo.createEntry(
          title: 'd5', content: 'b', entryDate: DateTime(2026, 12, 5));
      await diaryRepo.createEntry(
          title: 'd9', content: 'c', entryDate: DateTime(2026, 12, 9));

      final range = await diaryRepo.getEntriesInRange(
          DateTime(2026, 12, 1), DateTime(2026, 12, 5));
      expect(range.map((e) => e.title), ['d1', 'd5']);
    });
  });

  group('标签', () {
    test('getOrCreate 同名只建一个，重命名与删除生效', () async {
      final t1 = await tagRepo.getOrCreateTag('旅行');
      final t2 = await tagRepo.getOrCreateTag('旅行');
      expect(t1.id, t2.id);

      await tagRepo.renameTag(t1.id, '出游');
      final names = (await tagRepo.getAllTags()).map((t) => t.name);
      expect(names, contains('出游'));
      expect(names, isNot(contains('旅行')));

      await tagRepo.deleteTag(t1.id);
      final remaining = (await tagRepo.getAllTags()).map((t) => t.name);
      expect(remaining, isNot(contains('出游')));
    });
  });

  group('自定义心情类型', () {
    test('新增后能查到，使用中删除被拒绝，未使用可删除', () async {
      await moodRepo.addCustomMoodType(const MoodType(
        id: 'custom_relaxed',
        name: '放松',
        colorValue: 0xFF7FB685,
        iconName: '0',
        isCustom: true,
      ));
      final types = await moodRepo.getMoodTypes();
      expect(types.map((t) => t.id), contains('custom_relaxed'));

      final day = DateTime(2026, 12, 6);
      await moodRepo.setMood(day, 'custom_relaxed');
      await expectLater(
        () => moodRepo.deleteCustomMoodType('custom_relaxed'),
        throwsStateError,
      );

      await moodRepo.deleteMood(day);
      await moodRepo.deleteCustomMoodType('custom_relaxed');
      final after = await moodRepo.getMoodTypes();
      expect(after.map((t) => t.id), isNot(contains('custom_relaxed')));
    });
  });

  group('时光胶囊', () {
    test('新建、标记已读、删除全流程', () async {
      final id = await capsuleRepo.createCapsule(
        title: '给明年',
        content: '你好，未来的我',
        openDate: DateTime.now().add(const Duration(days: 365)),
      );
      var list = await capsuleRepo.getAllCapsules();
      expect(list.length, 1);
      expect(list.single.isOpened, isFalse);
      expect(list.single.canOpen, isFalse);

      await capsuleRepo.markOpened(id);
      list = await capsuleRepo.getAllCapsules();
      expect(list.single.isOpened, isTrue);

      await capsuleRepo.deleteCapsule(id);
      expect(await capsuleRepo.getAllCapsules(), isEmpty);
    });

    test('已过开启日期的胶囊 canOpen 为 true', () async {
      await capsuleRepo.createCapsule(
        title: '过去',
        content: '已经可以打开',
        openDate: DateTime.now().subtract(const Duration(days: 1)),
      );
      final list = await capsuleRepo.getAllCapsules();
      expect(list.single.canOpen, isTrue);
    });
  });

  group('设置键值', () {
    test('set/get/delete 往返', () async {
      await settingsRepo.set('theme_mode', 'dark');
      expect(await settingsRepo.get('theme_mode'), 'dark');
      await settingsRepo.set('theme_mode', 'light');
      expect(await settingsRepo.get('theme_mode'), 'light');
      await settingsRepo.delete('theme_mode');
      expect(await settingsRepo.get('theme_mode'), isNull);
    });
  });

  group('备份恢复', () {
    test('恢复 JSON：日记与心情都回来，重复恢复跳过', () async {
      final dir = await Directory.systemTemp.createTemp('todays_backup_');
      final file = File('${dir.path}/backup.json');
      await file.writeAsString(jsonEncode({
        'app': 'Todays',
        'version': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'entries': [
          {
            'id': 1,
            'title': '备份的日记',
            'content': '备份内容',
            'entryDate': DateTime(2026, 12, 6).toIso8601String(),
            'createdAt': DateTime(2026, 12, 6, 10).toIso8601String(),
            'updatedAt': DateTime(2026, 12, 6, 10).toIso8601String(),
            'tags': ['生活'],
            'images': [],
          },
        ],
        'moods': [
          {
            'date': DateTime(2026, 12, 6).toIso8601String(),
            'moodTypeId': 'happy',
            'note': null,
            'updatedAt': DateTime(2026, 12, 6, 10).toIso8601String(),
          },
        ],
      }));

      final service = BackupService(diaryRepo, moodRepo);
      final imported = await service.restoreJson(file);
      expect(imported, 1);
      final entries = await diaryRepo.getEntriesByDate(DateTime(2026, 12, 6));
      expect(entries.length, 1);
      expect(entries.single.title, '备份的日记');
      expect(entries.single.tags, ['生活']);
      final mood = await moodRepo.getMoodByDate(DateTime(2026, 12, 6));
      expect(mood?.moodTypeId, 'happy');

      // 再恢复一次：重复 id 跳过，导入 0 篇。
      expect(await service.restoreJson(file), 0);
      await dir.delete(recursive: true);
    });

    test('非 Todays 备份文件恢复时抛错', () async {
      final dir = await Directory.systemTemp.createTemp('todays_backup_');
      final file = File('${dir.path}/bad.json');
      await file.writeAsString(jsonEncode({'app': 'OtherApp'}));
      final service = BackupService(diaryRepo, moodRepo);
      await expectLater(
        () => service.restoreJson(file),
        throwsFormatException,
      );
      await dir.delete(recursive: true);
    });
  });
}
