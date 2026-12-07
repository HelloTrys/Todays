import 'dart:io';

import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:todays/data/database/app_database.dart'
    hide PluginPermission;
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/plugins/api/permissions.dart';

/// 插件元信息（从 .js 文件头注释解析）。
///
/// 文件头格式（示例插件见 assets/plugins/MoodStatistics.js）：
/// ```js
/// // @id mood-statistics
/// // @name 心情统计
/// // @version 1.0.0
/// // @author Todays
/// // @description 统计每种心情的出现次数与占比
/// // @permissions mood.read
/// ```
class PluginManifest {
  const PluginManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.author,
    required this.description,
    required this.permissions,
  });

  final String id;
  final String name;
  final String version;
  final String author;
  final String description;
  final List<PluginPermission> permissions;

  /// 解析 JS 文件头注释；缺 id/name/version 时抛错。
  static PluginManifest parse(String source) {
    final fields = <String, String>{};
    for (final line in source.split('\n')) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('// @')) break;
      final body = trimmed.substring(4).trim();
      final eq = body.indexOf(' ');
      if (eq <= 0) continue;
      fields[body.substring(0, eq).trim()] =
          body.substring(eq + 1).trim();
    }
    final id = fields['id'] ?? '';
    final name = fields['name'] ?? '';
    final version = fields['version'] ?? '';
    if (id.isEmpty || name.isEmpty || version.isEmpty) {
      throw const FormatException(
          '插件缺少元信息：文件头须包含 // @id、// @name、// @version');
    }
    if (!RegExp(r'^[a-z0-9][a-z0-9\-_]*$').hasMatch(id)) {
      throw const FormatException('插件 id 只能包含小写字母、数字、- 或 _');
    }
    final permissions = <PluginPermission>[];
    final rawPermissions = fields['permissions'] ?? '';
    for (final part in rawPermissions.split(',')) {
      final p = PluginPermission.byId(part.trim());
      if (p != null) permissions.add(p);
    }
    return PluginManifest(
      id: id,
      name: name,
      version: version,
      author: fields['author'] ?? '',
      description: fields['description'] ?? '',
      permissions: permissions,
    );
  }
}

/// 插件管理器：导入 / 安装 / 启用 / 禁用 / 卸载 / 权限管理。
///
/// 导入流程（需求文档 §八）：
/// 1. 文件选择器选 .js 文件；2. 检查格式与元信息；3. 基础源码检查
///    （拒绝包含 `eval(`、`Function(` 等危险调用的源码——仅为第一道检查，
///    真正隔离由独立运行时 + 受控 API 保证）；4. 展示权限申请；
/// 5. 用户确认后复制到应用私有插件目录并注册。
/// 未实现：.zip 插件包（manifest.json + index.js + assets）。
class PluginManager {
  PluginManager(this._database);
  final AppDatabase _database;

  Future<Directory> get _pluginDir async {
    final dir = await getApplicationDocumentsDirectory();
    final pluginDir = Directory('${dir.path}/plugins');
    if (!await pluginDir.exists()) {
      await pluginDir.create(recursive: true);
    }
    return pluginDir;
  }

  /// 基础源码检查：拒绝明显危险的调用。
  static void checkSource(String source) {
    const blocked = ['eval(', 'Function(', 'require(', 'import('];
    for (final pattern in blocked) {
      if (source.contains(pattern)) {
        throw FormatException('插件源码包含不允许的调用：$pattern');
      }
    }
  }

  /// 从文件选择器导入插件：返回解析出的元信息（供 UI 展示权限申请）。
  /// 用户确认后调用 [install] 完成安装。
  Future<({PluginManifest manifest, String source})> pickPlugin() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['js'],
    );
    final path = result?.files.single.path;
    if (path == null) {
      throw StateError('未选择文件');
    }
    final source = await File(path).readAsString();
    checkSource(source);
    final manifest = PluginManifest.parse(source);
    return (manifest: manifest, source: source);
  }

  /// 安装插件：复制源码到私有目录，注册并写入权限（默认全部拒绝，
  /// 用户在权限申请页勾选后才授予）。
  Future<void> install(
    PluginManifest manifest,
    String source,
    Set<PluginPermission> granted,
  ) async {
    final dir = await _pluginDir;
    final file = File('${dir.path}/${manifest.id}.js');
    await file.writeAsString(source);
    await _database.pluginDao.upsertPlugin(
      PluginRegistryCompanion.insert(
        id: manifest.id,
        name: manifest.name,
        version: manifest.version,
        author: Value(manifest.author),
        description: Value(manifest.description),
        entryPath: file.path,
        installedAt: DateTime.now(),
      ),
    );
    for (final permission in PluginPermission.values) {
      await _database.pluginDao.setPermission(
        manifest.id,
        permission.id,
        granted.contains(permission),
      );
    }
  }

  Future<List<PluginInfo>> listPlugins() async {
    final rows = await _database.pluginDao.allPlugins();
    return rows
        .map((r) => PluginInfo(
              id: r.id,
              name: r.name,
              version: r.version,
              author: r.author,
              description: r.description,
              entryPath: r.entryPath,
              enabled: r.enabled,
              installedAt: r.installedAt,
            ))
        .toList();
  }

  Future<void> setEnabled(String pluginId, bool enabled) =>
      _database.pluginDao.setPluginEnabled(pluginId, enabled);

  /// 卸载插件：删注册、删权限、删专属存储、删源码文件，并返回清理范围说明。
  Future<String> uninstall(String pluginId) async {
    final plugin = await _database.pluginDao.pluginById(pluginId);
    await _database.pluginDao.deletePlugin(pluginId);
    await _database.pluginDao.clearPluginStorage(pluginId);
    if (plugin != null) {
      final file = File(plugin.entryPath);
      if (await file.exists()) await file.delete();
    }
    return '已删除插件源码、权限记录与插件专属存储数据；你的日记与心情数据不受影响。';
  }

  Future<Set<PluginPermission>> grantedPermissions(
      String pluginId) async {
    final rows = await _database.pluginDao.permissionsOf(pluginId);
    return {
      for (final r in rows)
        if (r.granted) PluginPermission.byId(r.permission),
    }.whereType<PluginPermission>().toSet();
  }

  Future<void> setPermission(
          String pluginId, PluginPermission permission, bool granted) =>
      _database.pluginDao
          .setPermission(pluginId, permission.id, granted);

  /// 读取插件源码（运行前由 PluginHost 使用）。
  Future<String> readSource(String entryPath) =>
      File(entryPath).readAsString();
}
