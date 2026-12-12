import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/l10n/app_strings.dart';

/// 数据备份与恢复（JSON 完整备份，含日记、心情、标签、图片关联）。
///
/// - 导出：生成 todays-backup-<日期>.json，含图片文件清单（图片本体需随
///   备份目录一并保存时见 [exportBundle] 的说明）；
/// - 恢复：按 id 去重导入，重复数据跳过并计数返回。
/// - Markdown 导出：见 [exportMarkdown]（第四阶段已实现）。
/// 未实现：ZIP 一键打包（含图片本体）、备份版本管理。
class BackupService {
  BackupService(this._diaryRepo, this._moodRepo);

  final DiaryRepository _diaryRepo;
  final MoodRepository _moodRepo;

  Map<String, dynamic> _entryToJson(
    dynamic entry,
    List<String> tags,
    List<String> images,
  ) {
    return {
      'id': entry.id,
      'title': entry.title,
      'content': entry.content,
      'entryDate': entry.entryDate.toIso8601String(),
      'createdAt': entry.createdAt.toIso8601String(),
      'updatedAt': entry.updatedAt.toIso8601String(),
      'tags': tags,
      'images': images,
    };
  }

  /// 导出完整 JSON 备份并调起系统分享。
  Future<File> exportJson() async {
    final entries =
        await _diaryRepo.getEntriesInRange(DateTime(2000), DateTime(2100));
    final moods =
        await _moodRepo.getMoodsInRange(DateTime(2000), DateTime(2100));
    final data = {
      'app': 'Todays',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'entries': [
        for (final e in entries) _entryToJson(e, e.tags, e.imagePaths),
      ],
      'moods': [
        for (final m in moods)
          {
            'date': m.date.toIso8601String(),
            'moodTypeId': m.moodTypeId,
            'note': m.note,
            'updatedAt': m.updatedAt.toIso8601String(),
          },
      ],
    };
    final dir = await getApplicationDocumentsDirectory();
    final date = DateTime.now();
    final name =
        'todays-backup-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}.json';
    final file = File('${dir.path}/$name');
    await file.writeAsString(jsonEncode(data));
    return file;
  }

  Future<void> shareBackup() async {
    final file = await exportJson();
    await Share.shareXFiles([XFile(file.path)],
        text: AppStrings.current.backupShareText);
  }

  /// 导出全部日记为 Markdown 文本（按日期倒序）。
  Future<String> exportMarkdown() async {
    final entries =
        await _diaryRepo.getEntriesInRange(DateTime(2000), DateTime(2100));
    final buffer = StringBuffer(AppStrings.current.markdownExportTitle);
    for (final e in entries.reversed) {
      buffer.writeln('## ${e.entryDate.toString().substring(0, 10)}'
          '${e.title.isEmpty ? '' : ' ${e.title}'}\n');
      buffer.writeln(e.content);
      if (e.tags.isNotEmpty) {
        buffer.writeln(AppStrings.current.markdownTags(e.tags.join(', ')));
      }
      buffer.writeln('\n---\n');
    }
    return buffer.toString();
  }

  /// 从 JSON 备份恢复。返回实际导入的日记篇数（重复 id 跳过）。
  Future<int> restoreJson(File file) async {
    final raw = await file.readAsString();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data['app'] != 'Todays') {
      throw FormatException(AppStrings.current.notBackupFile);
    }
    var imported = 0;
    final entries = (data['entries'] as List?) ?? [];
    for (final item in entries) {
      final map = item as Map<String, dynamic>;
      final id = map['id'] as int?;
      if (id != null) {
        final existing = await _diaryRepo.getEntryById(id);
        if (existing != null) continue; // 重复数据检测：跳过
      }
      await _diaryRepo.createEntry(
        title: (map['title'] as String?) ?? '',
        content: (map['content'] as String?) ?? '',
        entryDate: DateTime.parse(map['entryDate'] as String),
        tags: (map['tags'] as List?)?.map((e) => e.toString()).toList() ?? [],
        // 图片关联也要恢复：之前没传 imagePaths，恢复后的日记全丢了图。
        // 注意：卸载重装后图片本体已不在，路径会失效，详情页/卡片
        // 有 errorBuilder 兜底，不会渲染异常。
        imagePaths:
            (map['images'] as List?)?.map((e) => e.toString()).toList() ?? [],
      );
      imported++;
    }
    final moods = (data['moods'] as List?) ?? [];
    for (final item in moods) {
      final map = item as Map<String, dynamic>;
      await _moodRepo.setMood(
        DateTime.parse(map['date'] as String),
        map['moodTypeId'] as String,
        note: map['note'] as String?,
      );
    }
    return imported;
  }
}
