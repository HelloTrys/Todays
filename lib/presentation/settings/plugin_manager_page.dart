import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/data/repositories/drift_repositories.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/plugins/api/permissions.dart';
import 'package:todays/plugins/manager/plugin_host.dart';
import 'package:todays/plugins/manager/plugin_manager.dart';

/// 插件管理中心（设置 → 插件管理）。
///
/// 已安装插件 / 导入插件 / 插件详情 / 启用 / 禁用 / 卸载 /
/// 权限管理 / 运行日志 / 运行示例。
class PluginManagerPage extends ConsumerStatefulWidget {
  const PluginManagerPage({super.key});

  @override
  ConsumerState<PluginManagerPage> createState() => _PluginManagerPageState();
}

class _PluginManagerPageState extends ConsumerState<PluginManagerPage> {
  List<PluginInfo>? _plugins;

  /// 导航栏玻璃开关：ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  @override
  void dispose() {
    _glass.dispose();
    super.dispose();
  }

  final Map<String, List<String>> _runLogs = {};
  final Map<String, dynamic> _runResults = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  PluginManager get _manager => PluginManager(ref.read(appDatabaseProvider));

  Future<void> _load() async {
    final list = await _manager.listPlugins();
    if (mounted) setState(() => _plugins = list);
  }

  Future<void> _import() async {
    try {
      final picked = await _manager.pickPlugin();
      final manifest = picked.manifest;
      if (!mounted) return;
      // 展示插件信息与权限申请，用户勾选后确认安装。
      final granted = await _askPermissions(manifest);
      if (granted == null) return;
      await _manager.install(manifest, picked.source, granted);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已安装插件：${manifest.name}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败：$e')),
        );
      }
    }
  }

  Future<Set<PluginPermission>?> _askPermissions(
      PluginManifest manifest) async {
    final granted = <PluginPermission>{...manifest.permissions};
    return showAppDialog<Set<PluginPermission>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('安装插件：${manifest.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('版本 ${manifest.version}'
                    '${manifest.author.isEmpty ? '' : ' · 作者 ${manifest.author}'}'),
                if (manifest.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(manifest.description),
                ],
                const SizedBox(height: 12),
                const Text('插件申请以下权限（可取消勾选）：',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                ...manifest.permissions.map((p) => CheckboxListTile(
                      // 弹窗内容区本身已有 24 内边距，这里贴着内容区左缘对齐。
                      contentPadding: EdgeInsets.zero,
                      title: Text(p.name),
                      subtitle: Text(p.description),
                      value: granted.contains(p),
                      onChanged: (v) {
                        setState(() {
                          if (v == true) {
                            granted.add(p);
                          } else {
                            granted.remove(p);
                          }
                        });
                      },
                    )),
                if (manifest.permissions.isEmpty) const Text('该插件不申请任何权限。'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(granted),
              child: const Text('安装'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(PluginInfo plugin) async {
    final db = ref.read(appDatabaseProvider);
    final manager = _manager;
    final granted = await manager.grantedPermissions(plugin.id);
    final host = PluginHost(
      plugin: plugin,
      grantedPermissions: granted,
      diaryRepository: DriftDiaryRepository(db),
      moodRepository: DriftMoodRepository(db),
      settingsRepository: DriftSettingsRepository(db),
      manager: manager,
    );
    final result = await host.run();
    if (!mounted) return;
    setState(() {
      _runLogs[plugin.id] = host.log;
      _runResults[plugin.id] = result;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result == null ? '插件运行失败，见运行日志' : '插件运行完成'),
      ),
    );
  }

  Future<void> _showDetail(PluginInfo plugin) async {
    final granted = await _manager.grantedPermissions(plugin.id);
    if (!mounted) return;
    await showAppDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(plugin.name),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('id：${plugin.id}'),
                Text('版本：${plugin.version}'),
                if (plugin.author.isNotEmpty) Text('作者：${plugin.author}'),
                if (plugin.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(plugin.description),
                ],
                const SizedBox(height: 12),
                const Text('权限（可随时撤销）：',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                ...PluginPermission.values.map((p) {
                  final has = granted.contains(p);
                  return SwitchListTile(
                    // 弹窗内容区本身已有 24 内边距，这里贴着内容区左缘对齐。
                    contentPadding: EdgeInsets.zero,
                    title: Text(p.name),
                    subtitle: Text(p.description),
                    value: has,
                    onChanged: (v) async {
                      await _manager.setPermission(plugin.id, p, v);
                      setState(() {
                        if (v) {
                          granted.add(p);
                        } else {
                          granted.remove(p);
                        }
                      });
                    },
                  );
                }),
                const SizedBox(height: 8),
                const Text('运行日志：',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                Text((_runLogs[plugin.id] ?? ['尚未运行']).join('\n')),
                if (_runResults[plugin.id] != null) ...[
                  const SizedBox(height: 8),
                  const Text('上次运行结果：',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  Text(_runResults[plugin.id].toString()),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plugins = _plugins;
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('插件管理'),
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
      ),
      body: plugins == null
          ? const Center(child: CircularProgressIndicator())
          : plugins.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 48),
                    child: Text(
                      '还没有安装插件。\n点右下角 + 导入 .js 插件文件。\n\n示例插件 MoodStatistics.js 在项目 assets/plugins/ 中。',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _glass.controller,
                  padding: EdgeInsets.fromLTRB(
                      AppTheme.paddingPage,
                      AppTheme.topInsetWithAppBar(context),
                      AppTheme.paddingPage,
                      96),
                  itemCount: plugins.length,
                  itemBuilder: (context, index) {
                    final plugin = plugins[index];
                    // 滚动列表里的卡片：不透明纯色面，无 BackdropFilter。
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PlainCard(
                        child: ListTile(
                          // 卡片内 ListTile 保留 16 内边距，与日记卡片一致。
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppTheme.paddingCard),
                          leading:
                              const IconBox(icon: Icons.extension_outlined),
                          title: Text(plugin.name),
                          subtitle: Text(
                              'v${plugin.version} · ${plugin.description}'),
                          trailing: SizedBox(
                            width: 52,
                            height: AppTheme.settingsTrailingHeight,
                            child: Center(
                              child: Switch(
                                value: plugin.enabled,
                                onChanged: (v) async {
                                  await _manager.setEnabled(plugin.id, v);
                                  await _load();
                                },
                              ),
                            ),
                          ),
                          onTap: () => _showDetail(plugin),
                          onLongPress: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final confirmed = await showAppDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text('卸载 ${plugin.name}？'),
                                content: const Text(
                                    '将删除插件源码、权限记录与插件专属存储数据；你的日记与心情数据不受影响。'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                    child: const Text('取消'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(true),
                                    child: const Text('卸载'),
                                  ),
                                ],
                              ),
                            );
                            if (!mounted) return;
                            if (confirmed == true) {
                              final msg = await _manager.uninstall(plugin.id);
                              await _load();
                              if (mounted) {
                                messenger.showSnackBar(
                                  SnackBar(content: Text(msg)),
                                );
                              }
                            }
                          },
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassFabShell(
            child: FloatingActionButton.small(
              heroTag: 'run_all',
              tooltip: '运行已启用的插件',
              backgroundColor:
                  Theme.of(context).colorScheme.primary.withOpacity(0.86),
              highlightElevation: 0,
              onPressed: () async {
                for (final p in _plugins ?? []) {
                  if (p.enabled) await _run(p);
                }
              },
              child: const Icon(Icons.play_arrow),
            ),
          ),
          const SizedBox(height: 12),
          GlassFabShell(
            child: FloatingActionButton(
              heroTag: 'import',
              tooltip: '导入插件',
              backgroundColor:
                  Theme.of(context).colorScheme.primary.withOpacity(0.86),
              highlightElevation: 0,
              onPressed: _import,
              child: const Icon(Icons.add),
            ),
          ),
        ],
      ),
    );
  }
}
