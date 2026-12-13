import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/plugins/api/permissions.dart';
import 'package:todays/plugins/api/plugin_network.dart';

/// Todays Plugin API（Host API）：插件唯一能调用的能力集合。
///
/// - 所有读写都经过宿主业务层（仓储接口），插件拿不到数据库句柄；
/// - 每次调用前检查权限，未授权抛 [PluginPermissionDenied]；
/// - 删除日记等危险操作由调用方（插件管理页）二次确认后才能执行，
///   本层只负责权限检查，不直接弹确认框。
class PluginPermissionDenied implements Exception {
  PluginPermissionDenied(this.permission);
  final PluginPermission permission;
  @override
  String toString() => '插件未获得权限：${permission.name}';
}

class TodaysPluginApi {
  TodaysPluginApi({
    required this.pluginId,
    required this.grantedPermissions,
    required this.diaryRepository,
    required this.moodRepository,
    required this.settingsRepository,
    this.networkService,
  });

  final String pluginId;
  final Set<PluginPermission> grantedPermissions;
  final DiaryRepository diaryRepository;
  final MoodRepository moodRepository;
  final SettingsRepository settingsRepository;

  /// 受控联网服务（宿主注入；为空时网络调用一律拒绝）。
  final PluginNetworkService? networkService;

  void _require(PluginPermission permission) {
    if (!grantedPermissions.contains(permission)) {
      throw PluginPermissionDenied(permission);
    }
  }

  // ---- 日记 API ----
  Future<List<Map<String, dynamic>>> getDiaries({
    String? start,
    String? end,
  }) async {
    _require(PluginPermission.diaryRead);
    final entries = await diaryRepository.getEntriesInRange(
      start == null ? DateTime(2000) : DateTime.parse(start),
      end == null ? DateTime(2100) : DateTime.parse(end),
    );
    return [
      for (final e in entries)
        {
          'id': e.id,
          'title': e.title,
          'content': e.content,
          'entryDate': e.entryDate.toIso8601String(),
          'tags': e.tags,
        },
    ];
  }

  Future<List<Map<String, dynamic>>> searchDiaries(String keyword) async {
    _require(PluginPermission.diaryRead);
    final entries = await diaryRepository.searchEntries(keyword: keyword);
    return [
      for (final e in entries)
        {
          'id': e.id,
          'title': e.title,
          'content': e.content,
          'entryDate': e.entryDate.toIso8601String(),
          'tags': e.tags,
        },
    ];
  }

  Future<int> getDiaryCount() async {
    _require(PluginPermission.diaryRead);
    return diaryRepository.countEntries();
  }

  Future<int> createDiary(Map<String, dynamic> args) async {
    _require(PluginPermission.diaryCreate);
    return diaryRepository.createEntry(
      title: (args['title'] as String?) ?? '',
      content: (args['content'] as String?) ?? '',
      entryDate: args['entryDate'] == null
          ? DateTime.now()
          : DateTime.parse(args['entryDate'] as String),
      tags: (args['tags'] as List?)?.map((e) => e.toString()).toList() ?? [],
    );
  }

  // ---- 心情 API ----
  Future<List<Map<String, dynamic>>> getMoods({
    String? start,
    String? end,
  }) async {
    _require(PluginPermission.moodRead);
    final moods = await moodRepository.getMoodsInRange(
      start == null ? DateTime(2000) : DateTime.parse(start),
      end == null ? DateTime(2100) : DateTime.parse(end),
    );
    return [
      for (final m in moods)
        {
          'date': m.date.toIso8601String(),
          'moodTypeId': m.moodTypeId,
          'note': m.note,
        },
    ];
  }

  Future<List<Map<String, dynamic>>> getMoodTypes() async {
    _require(PluginPermission.moodRead);
    final types = await moodRepository.getMoodTypes();
    return [
      for (final t in types)
        {
          'id': t.id,
          'name': t.name,
          'colorValue': t.colorValue,
          'isCustom': t.isCustom,
        },
    ];
  }

  Future<void> setMood(Map<String, dynamic> args) async {
    _require(PluginPermission.moodWrite);
    await moodRepository.setMood(
      DateTime.parse(args['date'] as String),
      args['moodTypeId'] as String,
      note: args['note'] as String?,
    );
  }

  // ---- 插件专属存储 API（每个插件只能访问自己的空间） ----
  Future<String?> storageGet(String key) async {
    _require(PluginPermission.storage);
    return settingsRepository.get('plugin:$pluginId:$key');
  }

  Future<void> storageSet(String key, String value) async {
    _require(PluginPermission.storage);
    await settingsRepository.set('plugin:$pluginId:$key', value);
  }

  // ---- 受控联网 API（network 权限，默认关） ----
  Future<Map<String, dynamic>> httpRequest(Map<String, dynamic> args) async {
    if (!grantedPermissions.contains(PluginPermission.network)) {
      AppLogger.warn('plugin_network', '插件 $pluginId 未授权联网，调用被拒绝');
      throw PluginPermissionDenied(PluginPermission.network);
    }
    final service = networkService;
    if (service == null) {
      throw PluginNetworkException('unavailable', '插件联网不可用');
    }
    return service.request(args);
  }

  /// 供宿主按方法名分发 JS 调用。返回 JSON 可序列化结果。
  Future<dynamic> dispatch(String method, Map<String, dynamic> args) {
    switch (method) {
      case 'diary.get':
        return getDiaries(
            start: args['start'] as String?, end: args['end'] as String?);
      case 'diary.search':
        return searchDiaries(args['keyword'] as String? ?? '');
      case 'diary.count':
        return getDiaryCount();
      case 'diary.create':
        return createDiary(args);
      case 'mood.get':
        return getMoods(
            start: args['start'] as String?, end: args['end'] as String?);
      case 'mood.types':
        return getMoodTypes();
      case 'mood.set':
        return setMood(args);
      case 'storage.get':
        return storageGet(args['key'] as String? ?? '');
      case 'network.request':
        return httpRequest(args);
      case 'storage.set':
        return storageSet(
            args['key'] as String? ?? '', args['value'] as String? ?? '');
      default:
        throw UnsupportedError('未知的插件 API：$method');
    }
  }
}
