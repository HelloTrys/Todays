import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';

void main() {
  group('AppLogBuffer 环形上限', () {
    test('超过上限只保留最近 N 条，最旧的被覆盖', () {
      final buffer = AppLogBuffer(maxEntries: 5);
      for (var i = 1; i <= 8; i++) {
        buffer.add('log-$i');
      }
      expect(buffer.length, 5);
      expect(buffer.entries, ['log-4', 'log-5', 'log-6', 'log-7', 'log-8']);
    });

    test('load 旧日志时同样按上限裁剪并忽略空行', () {
      final buffer = AppLogBuffer(maxEntries: 3);
      buffer.load(['a', '', 'b', 'c', 'd']);
      expect(buffer.entries, ['b', 'c', 'd']);
      expect(buffer.exportText(), 'b\nc\nd');
    });
  });

  group('LogExportTapCounter 连点触发', () {
    test('点 5 次不触发，第 6 次触发且计数重置', () {
      final counter = LogExportTapCounter();
      final start = DateTime(2026, 12, 11, 17, 0, 0);
      for (var i = 0; i < 5; i++) {
        expect(
          counter.registerTap(start.add(Duration(milliseconds: i * 200))),
          isFalse,
          reason: '第 ${i + 1} 次点击不应触发导出',
        );
      }
      expect(
        counter.registerTap(start.add(const Duration(milliseconds: 1000))),
        isTrue,
        reason: '第 6 次点击（大于 5 次）应触发导出',
      );
      expect(counter.count, 0);
    });

    test('两次点击间隔太久会重新计数，日常误触不会累积触发', () {
      final counter = LogExportTapCounter();
      final start = DateTime(2026, 12, 11, 17, 0, 0);
      for (var i = 0; i < 5; i++) {
        counter.registerTap(start.add(Duration(milliseconds: i * 200)));
      }
      // 隔了 10 秒再点：应重新从 1 开始，而不是直接触发。
      expect(
        counter.registerTap(start.add(const Duration(seconds: 10))),
        isFalse,
      );
      expect(counter.count, 1);
    });
  });

  group('AppLogger 持久化', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('todays_log_test_');
      await AppLogger.resetForTesting();
    });

    tearDown(() async {
      await AppLogger.resetForTesting();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('日志写入文件，重启（重新初始化）后仍能读回', () async {
      await AppLogger.initialize(directory: tempDir);
      AppLogger.info('reminder', '测试提醒排程成功');
      AppLogger.error('reminder', '模拟失败', StateError('boom'));
      await AppLogger.flush();

      final file = File('${tempDir.path}/todays_logs.txt');
      expect(await file.exists(), isTrue);
      final saved = await file.readAsString();
      expect(saved, contains('[INFO] [reminder] 测试提醒排程成功'));
      expect(saved, contains('[ERROR] [reminder] 模拟失败'));

      // 模拟重启：清掉内存状态后重新初始化，应读回之前的日志。
      await AppLogger.resetForTesting();
      await AppLogger.initialize(directory: tempDir);
      final exported = await AppLogger.exportText();
      expect(exported, contains('测试提醒排程成功'));
      expect(exported, contains('最多保留 ${AppLogger.maxEntries} 条'));
    });

    test('条数超过上限时文件里也只保留最近的', () async {
      await AppLogger.initialize(directory: tempDir);
      for (var i = 0; i < AppLogger.maxEntries + 25; i++) {
        AppLogger.info('test', 'entry-$i');
      }
      await AppLogger.flush();
      expect(AppLogger.entryCount, AppLogger.maxEntries);
      final exported = await AppLogger.exportText();
      expect(exported, contains('entry-${AppLogger.maxEntries + 24}'));
      expect(exported, isNot(contains('entry-0\n')));
    });
  });
}
