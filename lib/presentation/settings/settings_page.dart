import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/infrastructure/backup/backup_service.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/presentation/capsule/capsule_page.dart';
import 'package:todays/presentation/search/search_page.dart';
import 'package:todays/presentation/settings/plugin_manager_page.dart';
import 'package:todays/presentation/stats/stats_page.dart';

/// 设置页：主题、周起始日、每日一句、每日提醒、应用锁、备份恢复、时光胶囊、插件管理。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final weekStart = ref.watch(weekStartDayProvider);
    final quoteEnabled = ref.watch(dailyQuoteEnabledProvider);
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: AppTheme.pagePadding(context),
        children: [
          _section(context, '外观'),
          _themeTile(context, ref, themeMode),
          SwitchListTile(
            title: const Text('每日一句'),
            subtitle: const Text('在首页日历下方显示一句简短文字'),
            value: quoteEnabled,
            onChanged: (v) =>
                ref.read(dailyQuoteEnabledProvider.notifier).setEnabled(v),
          ),
          ListTile(
            title: const Text('每周起始日'),
            trailing: DropdownButton<int>(
              value: weekStart,
              items: const [
                DropdownMenuItem(value: 0, child: Text('周日')),
                DropdownMenuItem(value: 1, child: Text('周一')),
              ],
              onChanged: (v) {
                if (v != null) {
                  ref.read(weekStartDayProvider.notifier).setDay(v);
                }
              },
            ),
          ),
          _section(context, '记录'),
          ListTile(
            leading: const Icon(Icons.search),
            title: const Text('搜索日记'),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SearchPage())),
          ),
          ListTile(
            leading: const Icon(Icons.bar_chart_outlined),
            title: const Text('心情统计与年度心情图'),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const StatsPage())),
          ),
          ListTile(
            leading: const Icon(Icons.mail_outline),
            title: const Text('时光胶囊'),
            subtitle: const Text('写一封给未来自己的信'),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const CapsulePage())),
          ),
          _section(context, '提醒与隐私'),
          _ReminderTile(),
          _AppLockTile(),
          _section(context, '数据'),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('导出备份（JSON）'),
            subtitle: const Text('含日记、心情与标签，可分享保存'),
            onTap: () async {
              final service = BackupService(
                ref.read(diaryRepositoryProvider),
                ref.read(moodRepositoryProvider),
              );
              await service.shareBackup();
            },
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('从备份恢复'),
            subtitle: const Text('选择 Todays 的 JSON 备份文件，重复数据自动跳过'),
            onTap: () async {
              final result = await FilePicker.platform.pickFiles(
                type: FileType.custom,
                allowedExtensions: ['json'],
              );
              final path = result?.files.single.path;
              if (path == null) return;
              final service = BackupService(
                ref.read(diaryRepositoryProvider),
                ref.read(moodRepositoryProvider),
              );
              try {
                final count = await service.restoreJson(File(path));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('已恢复 $count 篇日记')),
                  );
                }
                refreshHome(ref);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('恢复失败：$e')),
                  );
                }
              }
            },
          ),
          _section(context, '扩展'),
          ListTile(
            leading: const Icon(Icons.extension_outlined),
            title: const Text('插件管理'),
            subtitle: const Text('导入、启用、卸载 JavaScript 插件'),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PluginManagerPage())),
          ),
          _section(context, '关于'),
          // 版本信息：独立卡片。
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppTheme.paddingCard),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withOpacity(0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.calendar_month,
                      size: 28,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Todays',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w600),
                        ),
                        SizedBox(height: 3),
                        Text(
                          '版本 0.1.0\n数据默认只保存在本地，不上传。',
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 查看更多：底部独立卡片，与版本信息拉开间距。
          Card(
            child: InkWell(
              borderRadius:
                  BorderRadius.circular(AppTheme.radiusCard),
              onTap: () async {
                final uri = Uri.parse('https://projects.kusteo.com/todays');
                final ok = await launchUrl(uri,
                    mode: LaunchMode.externalApplication);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('无法打开链接，请检查网络后重试')),
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.paddingCard),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.open_in_browser_outlined,
                        size: 20,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '查看更多',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 3),
                          Text(
                            'projects.kusteo.com/todays',
                            style: TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Text(title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).textTheme.bodySmall?.color,
          )),
    );
  }

  Widget _themeTile(BuildContext context, WidgetRef ref, ThemeMode mode) {
    return ListTile(
      title: const Text('主题'),
      trailing: DropdownButton<ThemeMode>(
        value: mode,
        items: const [
          DropdownMenuItem(value: ThemeMode.system, child: Text('跟随系统')),
          DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
          DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
        ],
        onChanged: (v) {
          if (v != null) {
            ref.read(themeModeProvider.notifier).setMode(v);
          }
        },
      ),
    );
  }
}

/// 每日提醒开关与时间设置。
class _ReminderTile extends ConsumerStatefulWidget {
  @override
  ConsumerState<_ReminderTile> createState() => _ReminderTileState();
}

class _ReminderTileState extends ConsumerState<_ReminderTile> {
  bool _enabled = false;
  String _time = '20:00';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(settingsRepositoryProvider);
    final enabled = await repo.get(SettingKeys.reminderEnabled);
    final time = await repo.get(SettingKeys.reminderTime);
    if (!mounted) return;
    setState(() {
      _enabled = enabled == 'true';
      _time = time ?? '20:00';
      _loaded = true;
    });
  }

  Future<void> _apply(bool enabled, String time) async {
    final repo = ref.read(settingsRepositoryProvider);
    await repo.set(SettingKeys.reminderEnabled, enabled.toString());
    await repo.set(SettingKeys.reminderTime, time);
    if (enabled) {
      final text = await repo.get(SettingKeys.reminderText) ?? '';
      await ReminderService.scheduleDaily(time: time, text: text);
    } else {
      await ReminderService.cancelDaily();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const ListTile(title: Text('每日提醒'));
    return Column(
      children: [
        SwitchListTile(
          title: const Text('每日提醒'),
          subtitle: Text(_enabled ? '每天 $_time 提醒你写日记' : '已关闭'),
          value: _enabled,
          onChanged: (v) async {
            setState(() => _enabled = v);
            await _apply(v, _time);
          },
        ),
        if (_enabled)
          ListTile(
            title: const Text('提醒时间'),
            trailing: Text(_time),
            onTap: () async {
              final parts = _time.split(':');
              final picked = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(
                  hour: int.tryParse(parts[0]) ?? 20,
                  minute: int.tryParse(parts[1]) ?? 0,
                ),
              );
              if (picked != null) {
                final time =
                    '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                setState(() => _time = time);
                await _apply(true, time);
              }
            },
          ),
      ],
    );
  }
}

/// 应用锁开关与 PIN 设置。
class _AppLockTile extends ConsumerStatefulWidget {
  @override
  ConsumerState<_AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends ConsumerState<_AppLockTile> {
  bool _enabled = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = AppLockService(ref.read(settingsRepositoryProvider));
    final enabled = await service.isEnabled;
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _loaded = true;
    });
  }

  Future<void> _setPin() async {
    final controller = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('设置应用密码'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: const InputDecoration(hintText: '4-6 位数字'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (pin == null || pin.length < 4) return;
    final service = AppLockService(ref.read(settingsRepositoryProvider));
    await service.setPin(pin);
    if (!mounted) return;
    setState(() => _enabled = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('应用锁已开启')),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const ListTile(title: Text('应用锁'));
    return SwitchListTile(
      title: const Text('应用锁'),
      subtitle: const Text('打开 App 时需要密码或生物识别'),
      value: _enabled,
      onChanged: (v) async {
        if (v) {
          await _setPin();
        } else {
          final service = AppLockService(ref.read(settingsRepositoryProvider));
          await service.setEnabled(false);
          setState(() => _enabled = false);
        }
      },
    );
  }
}
