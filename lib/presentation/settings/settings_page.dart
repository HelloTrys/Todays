import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/infrastructure/backup/backup_service.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/presentation/capsule/capsule_page.dart';
import 'package:todays/presentation/search/search_page.dart';
import 'package:todays/presentation/settings/plugin_manager_page.dart';
import 'package:todays/presentation/stats/stats_page.dart';

/// 设置页：主题、周起始日、每日一句、每日提醒、应用锁、备份恢复、时光胶囊、插件管理。
///
/// 全部内容统一为纯色卡片盒子：每个分组一张独立卡片，行与行之间
/// 用细分隔线；行首图标全部是 44×44 圆角盒子 + 22 字形（IconBox），
/// 标题 16/500、副标题 13，尾部控件对齐在同一基线上。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  /// 导航栏玻璃开关：ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  @override
  void dispose() {
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final weekStart = ref.watch(weekStartDayProvider);
    final quoteEnabled = ref.watch(dailyQuoteEnabledProvider);
    final secondary = Theme.of(context).textTheme.bodySmall?.color;
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('设置'),
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
      ),
      body: ListView(
        controller: _glass.controller,
        padding: AppTheme.pagePadding(context),
        children: [
          _section(context, '外观'),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.palette_outlined,
                title: '主题',
                trailing: DropdownButtonHideUnderline(
                  child: DropdownButton<ThemeMode>(
                    value: themeMode,
                    style: const TextStyle(fontSize: 15),
                    items: const [
                      DropdownMenuItem(
                          value: ThemeMode.system, child: Text('跟随系统')),
                      DropdownMenuItem(
                          value: ThemeMode.light, child: Text('浅色')),
                      DropdownMenuItem(
                          value: ThemeMode.dark, child: Text('深色')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ref.read(themeModeProvider.notifier).setMode(v);
                      }
                    },
                  ),
                ),
              ),
              _SettingsRow(
                icon: Icons.format_quote,
                title: '每日一句',
                subtitle: '在首页日历下方显示一句简短文字',
                trailing: Switch(
                  value: quoteEnabled,
                  onChanged: (v) => ref
                      .read(dailyQuoteEnabledProvider.notifier)
                      .setEnabled(v),
                ),
              ),
              _SettingsRow(
                icon: Icons.calendar_view_week_outlined,
                title: '每周起始日',
                trailing: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: weekStart,
                    style: const TextStyle(fontSize: 15),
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
              ),
            ],
          ),
          _section(context, '记录'),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.search,
                title: '搜索日记',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SearchPage())),
              ),
              _SettingsRow(
                icon: Icons.bar_chart_outlined,
                title: '心情统计与年度心情图',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const StatsPage())),
              ),
              _SettingsRow(
                icon: Icons.mail_outline,
                title: '时光胶囊',
                subtitle: '写一封给未来自己的信',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CapsulePage())),
              ),
            ],
          ),
          _section(context, '提醒与隐私'),
          _SettingsCard(
            children: [
              _ReminderTile(),
              _AppLockTile(),
            ],
          ),
          _section(context, '数据'),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.backup_outlined,
                title: '导出备份（JSON）',
                subtitle: '含日记、心情与标签，可分享保存',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () async {
                  final service = BackupService(
                    ref.read(diaryRepositoryProvider),
                    ref.read(moodRepositoryProvider),
                  );
                  await service.shareBackup();
                },
              ),
              _SettingsRow(
                icon: Icons.restore,
                title: '从备份恢复',
                subtitle: '选择 Todays 的 JSON 备份文件，重复数据自动跳过',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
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
            ],
          ),
          _section(context, '扩展'),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.extension_outlined,
                title: '插件管理',
                subtitle: '导入、启用、卸载 JavaScript 插件',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const PluginManagerPage())),
              ),
            ],
          ),
          _section(context, '关于'),
          // 关于：一张卡片里两行——版本信息 + 查看更多，图标盒子、
          // 字号、间距完全一致，不再是两张大小不同的卡片。
          _SettingsCard(
            children: [
              const _SettingsRow(
                icon: Icons.calendar_month,
                title: 'Todays',
                subtitle: '版本 0.1.0\n数据默认只保存在本地，不上传。',
              ),
              _SettingsRow(
                icon: Icons.open_in_browser_outlined,
                title: '查看更多',
                subtitle: 'projects.kusteo.com/todays',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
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
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _section(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).textTheme.bodySmall?.color,
          )),
    );
  }
}

/// 设置分组卡片：纯色盒子，行与行之间用细分隔线隔开。
///
/// 分隔线缩进 56（图标盒子 44 + 间距 12），与各行标题左缘对齐。
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return PlainCard(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.paddingCard),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(indent: 56, height: 1),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// 设置行：图标盒子 + 标题/副标题 + 尾部控件，整页统一规格。
///
/// - 图标：44×44 圆角盒子 + 22 字形（IconBox）；
/// - 标题 16/500，副标题 13；
/// - 尾部（箭头、开关、下拉）对齐在同一基线上。
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            IconBox(icon: icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ],
        ),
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
    if (!_loaded) {
      return const _SettingsRow(
        icon: Icons.notifications_outlined,
        title: '每日提醒',
      );
    }
    final secondary = Theme.of(context).textTheme.bodySmall?.color;
    return Column(
      children: [
        _SettingsRow(
          icon: Icons.notifications_outlined,
          title: '每日提醒',
          subtitle: _enabled ? '每天 $_time 提醒你写日记' : '已关闭',
          trailing: Switch(
            value: _enabled,
            onChanged: (v) async {
              setState(() => _enabled = v);
              await _apply(v, _time);
            },
          ),
        ),
        if (_enabled) ...[
          const Divider(indent: 56, height: 1),
          _SettingsRow(
            icon: Icons.access_time,
            title: '提醒时间',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_time, style: const TextStyle(fontSize: 15)),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right, size: 20, color: secondary),
              ],
            ),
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
    final pin = await showAppDialog<String>(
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
    if (!_loaded) {
      return const _SettingsRow(
        icon: Icons.lock_outline,
        title: '应用锁',
      );
    }
    return _SettingsRow(
      icon: Icons.lock_outline,
      title: '应用锁',
      subtitle: '打开 App 时需要密码或生物识别',
      trailing: Switch(
        value: _enabled,
        onChanged: (v) async {
          if (v) {
            await _setPin();
          } else {
            final service =
                AppLockService(ref.read(settingsRepositoryProvider));
            await service.setEnabled(false);
            setState(() => _enabled = false);
          }
        },
      ),
    );
  }
}
