import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/theme/motion.dart';
import 'package:todays/data/repositories/drift_repositories.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/plugins/api/permissions.dart';
import 'package:todays/plugins/manager/plugin_host.dart';
import 'package:todays/plugins/api/plugin_network.dart';
import 'package:todays/plugins/manager/plugin_manager.dart';

/// 权限文案在 AppStrings 里的 key 后缀。注意 [PluginPermission.name]
/// 是中文展示名（枚举字段遮蔽了 Enum.name），不能直接当 key 用，
/// 这里按枚举值显式映射到 diaryRead 之类的标识。
String _permissionKey(PluginPermission p) => switch (p) {
      PluginPermission.diaryRead => 'diaryRead',
      PluginPermission.diaryCreate => 'diaryCreate',
      PluginPermission.diaryUpdate => 'diaryUpdate',
      PluginPermission.diaryDelete => 'diaryDelete',
      PluginPermission.moodRead => 'moodRead',
      PluginPermission.moodWrite => 'moodWrite',
      PluginPermission.uiWidgets => 'uiWidgets',
      PluginPermission.notifications => 'notifications',
      PluginPermission.storage => 'storage',
      PluginPermission.network => 'network',
    };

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
  final Set<String> _running = {};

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
    final s = AppStrings.of(context);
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
          SnackBar(content: Text(s.pluginInstalled(manifest.name))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.importFailed(e))),
        );
      }
    }
  }

  Future<Set<PluginPermission>?> _askPermissions(
      PluginManifest manifest) async {
    final s = AppStrings.of(context);
    // 联网权限默认不勾选，用户需主动开启。
    final granted = <PluginPermission>{
      ...manifest.permissions.where((p) => p != PluginPermission.network),
    };
    return showAppDialog<Set<PluginPermission>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(s.installPlugin(manifest.name)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.pluginVersion(manifest.version)}'
                    '${manifest.author.isEmpty ? '' : ' · ${s.pluginAuthorLine(manifest.author)}'}'),
                if (manifest.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(manifest.description),
                ],
                const SizedBox(height: 12),
                Text(s.pluginPermissionsIntro,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                ...manifest.permissions.map((p) => CheckboxListTile(
                      // 弹窗内容区本身已有 24 内边距，这里贴着内容区左缘对齐。
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.permissionName(_permissionKey(p))),
                      subtitle: Text(s.permissionDesc(_permissionKey(p))),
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
                if (manifest.permissions.isEmpty) Text(s.pluginNoPermissions),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(s.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(granted),
              child: Text(s.install),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(PluginInfo plugin) async {
    final s0 = AppStrings.of(context);
    if (!plugin.enabled) {
      AppLogger.warn('plugin', '插件 ${plugin.id} 未启用，运行被拦截');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s0.pluginDisabledHint(plugin.name))),
      );
      return;
    }
    if (_running.contains(plugin.id)) return;
    setState(() => _running.add(plugin.id));
    AppLogger.info('plugin', '开始运行插件 ${plugin.id} v${plugin.version}');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(s0.pluginRunning(plugin.name)),
        duration: const Duration(seconds: 30),
      ),
    );
    try {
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
        confirmNetworkHost: (host) async {
          if (!mounted) return false;
          final s = AppStrings.of(context);
          final allowed = await showAppDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(s.pluginNetworkConfirmTitle),
              content: Text(s.pluginNetworkConfirmBody(plugin.name, host)),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(s.cancel),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(s.pluginNetworkAllow),
                ),
              ],
            ),
          );
          return allowed ?? false;
        },
      );
      final result = await host.run();
      for (final line in host.log) {
        AppLogger.info('plugin', '${plugin.id}：$line');
      }
      if (!mounted) return;
      setState(() {
        _runLogs[plugin.id] = host.log;
        _runResults[plugin.id] = result;
      });
      final s = AppStrings.of(context);
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result == null
              ? '${s.pluginRunFailed}：${host.log.isEmpty ? '' : host.log.last}'
              : s.pluginRunDone),
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      AppLogger.error('plugin', '插件 ${plugin.id} 运行异常：$e');
      if (mounted) {
        setState(() => _runLogs[plugin.id] = ['$e']);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${s0.pluginRunFailed}：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _running.remove(plugin.id));
    }
  }

  Future<void> _showDetail(PluginInfo plugin) async {
    final s = AppStrings.of(context);
    final granted = await _manager.grantedPermissions(plugin.id);
    final settings = DriftSettingsRepository(ref.read(appDatabaseProvider));
    final network =
        PluginNetworkService(pluginId: plugin.id, settingsRepository: settings);
    var allowedHosts = await network.allowedHosts();
    // 通用插件配置（endpoint/apiKey/model），存插件专属存储 aiConfig。
    var config = <String, dynamic>{};
    final rawConfig = await settings.get('plugin:${plugin.id}:aiConfig');
    if (rawConfig != null) {
      try {
        config = (jsonDecode(rawConfig) as Map).cast<String, dynamic>();
      } catch (_) {}
    }
    final endpointCtrl =
        TextEditingController(text: config['endpoint']?.toString() ?? '');
    final apiKeyCtrl =
        TextEditingController(text: config['apiKey']?.toString() ?? '');
    final modelCtrl =
        TextEditingController(text: config['model']?.toString() ?? '');
    var configSaving = false;
    String? configStatus;
    var configStatusError = false;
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
                Text('id: ${plugin.id}'),
                Text(s.pluginVersionLine(plugin.version)),
                if (plugin.author.isNotEmpty)
                  Text(s.pluginAuthorLine(plugin.author)),
                if (plugin.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(plugin.description),
                ],
                const SizedBox(height: 12),
                Text(s.pluginPermissionsRevoke,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                ...PluginPermission.values.map((p) {
                  final has = granted.contains(p);
                  return SwitchListTile(
                    // 弹窗内容区本身已有 24 内边距，这里贴着内容区左缘对齐。
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.permissionName(_permissionKey(p))),
                    subtitle: Text(s.permissionDesc(_permissionKey(p))),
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
                const SizedBox(height: 12),
                Text(s.pluginAllowedHosts,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                if (allowedHosts.isEmpty) Text(s.pluginNoAllowedHosts),
                ...allowedHosts.map((host) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(host),
                      trailing: IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () async {
                          await network.removeHost(host);
                          setState(() => allowedHosts.remove(host));
                        },
                      ),
                    )),
                const SizedBox(height: 12),
                Text(s.pluginConfig,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(s.pluginConfigHint),
                const SizedBox(height: 8),
                TextField(
                  controller: endpointCtrl,
                  decoration:
                      InputDecoration(labelText: s.pluginConfigEndpoint),
                  keyboardType: TextInputType.url,
                ),
                TextField(
                  controller: apiKeyCtrl,
                  decoration: InputDecoration(labelText: s.pluginConfigApiKey),
                  obscureText: true,
                ),
                TextField(
                  controller: modelCtrl,
                  decoration: InputDecoration(labelText: s.pluginConfigModel),
                ),
                const SizedBox(height: 8),
                // 保存状态直接显示在弹窗内：SnackBar 在弹窗遮罩下看不见，
                // 之前保存成功也像没反应。
                if (configStatus != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    configStatus!,
                    style: TextStyle(
                      color: configStatusError
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: configSaving
                        ? null
                        : () async {
                            setState(() {
                              configSaving = true;
                              configStatus = s.pluginConfigSaving;
                              configStatusError = false;
                            });
                            try {
                              await settings.set(
                                'plugin:${plugin.id}:aiConfig',
                                jsonEncode({
                                  'endpoint': endpointCtrl.text.trim(),
                                  'apiKey': apiKeyCtrl.text.trim(),
                                  'model': modelCtrl.text.trim(),
                                }),
                              );
                              setState(() {
                                configSaving = false;
                                configStatus = s.pluginConfigSaved;
                                configStatusError = false;
                              });
                            } catch (e) {
                              setState(() {
                                configSaving = false;
                                configStatus = s.pluginConfigSaveFailed('$e');
                                configStatusError = true;
                              });
                            }
                          },
                    child: configSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(s.save),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _running.contains(plugin.id)
                        ? null
                        : () async {
                            Navigator.of(context).pop();
                            await _run(plugin);
                          },
                    icon: const Icon(Icons.play_arrow),
                    label: Text(s.pluginRun),
                  ),
                ),
                const SizedBox(height: 8),
                Text(s.pluginRunLog,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text((_runLogs[plugin.id] ?? [s.pluginNotRunYet]).join('\n')),
                if (_runResults[plugin.id] != null) ...[
                  const SizedBox(height: 8),
                  Text(s.pluginLastResult,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(_runResults[plugin.id].toString()),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(s.close),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final plugins = _plugins;
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(s.pluginManager),
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
      ),
      body: plugins == null
          ? const RowListSkeleton()
          : plugins.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Text(
                      s.pluginEmpty,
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
                      child: EntranceItem(
                        itemKey: 'plugin-$index',
                        index: index,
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
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: s.pluginRun,
                                  icon: _running.contains(plugin.id)
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2),
                                        )
                                      : const Icon(Icons.play_arrow),
                                  onPressed: _running.contains(plugin.id)
                                      ? null
                                      : () => _run(plugin),
                                ),
                                SizedBox(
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
                              ],
                            ),
                            onTap: () => _showDetail(plugin),
                            onLongPress: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              final confirmed = await showAppDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: Text(s.uninstallPlugin(plugin.name)),
                                  content: Text(s.uninstallPluginBody),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(false),
                                      child: Text(s.cancel),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(true),
                                      child: Text(s.uninstall),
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
              tooltip: s.runEnabledPlugins,
              backgroundColor:
                  Theme.of(context).colorScheme.primary.withOpacity(0.86),
              highlightElevation: 0,
              onPressed: () async {
                final enabled =
                    (_plugins ?? []).where((p) => p.enabled).toList();
                if (enabled.isEmpty) {
                  AppLogger.warn('plugin', '运行全部：没有已启用的插件');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(s.pluginNoneEnabled)),
                  );
                  return;
                }
                for (final p in enabled) {
                  await _run(p);
                }
              },
              child: const Icon(Icons.play_arrow),
            ),
          ),
          const SizedBox(height: 12),
          GlassFabShell(
            child: FloatingActionButton(
              heroTag: 'import',
              tooltip: s.importPlugin,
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
