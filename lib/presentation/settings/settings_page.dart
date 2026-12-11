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
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/system/app_settings_opener.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/presentation/capsule/capsule_page.dart';
import 'package:todays/presentation/onboarding/onboarding_page.dart';
import 'package:todays/presentation/search/search_page.dart';
import 'package:todays/presentation/settings/plugin_manager_page.dart';
import 'package:todays/presentation/stats/stats_page.dart';

/// 设置页：主题、周起始日、每日提醒、应用锁、备份恢复、时光胶囊、插件管理。
///
/// 全部内容统一为纯色卡片盒子：每个分组一张独立卡片，行与行之间
/// 用细分隔线；行首图标全部是 44×44 圆角盒子 + 22 字形（IconBox），
/// 标题 16/500、副标题 13，尾部控件对齐在同一基线上。
///
/// 交互说明（2026-12-08 修过点击无反应的问题）：
/// - 主题、每周起始日不用 DropdownButton（它的 Overlay 菜单在
///   本页容易出现白底弹窗、点不中的情况），改成整行点击弹出
///   底部选项单，点选后立即生效；
/// - 提醒时间不用系统 showTimePicker，改成底部滚轮时间选择器，
///   样式与主题一致。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  /// 导航栏玻璃开关：ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  /// 隐藏日志导出入口：关于卡片头部（图标 + 名称 + 版本整行）
  /// 连续点超过 5 次（第 6 次）才触发。之前全程无反馈，用户
  /// 分不清是没点够、计数被重置还是已经触发在等待；现在点到
  /// 第 3 次起提示还差几次，触发瞬间提示正在打开。
  final _logExportTaps = LogExportTapCounter();

  Future<void> _onAboutAppNameTap() async {
    final messenger = ScaffoldMessenger.of(context);
    if (!_logExportTaps.registerTap()) {
      final remaining = _logExportTaps.requiredTaps - _logExportTaps.count;
      if (_logExportTaps.count >= 3) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('再点 $remaining 次导出日志'),
              duration: const Duration(milliseconds: 900),
            ),
          );
      }
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('正在打开日志导出…'),
          duration: Duration(seconds: 2),
        ),
      );
    final result = await exportLogsToUserChosenFile();
    if (!mounted) return;
    final message = switch (result) {
      LogExportResult.saved => '日志已保存',
      LogExportResult.cancelled => '已取消保存日志',
      LogExportResult.failed => '日志保存失败，请重试',
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  @override
  void dispose() {
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final weekStart = ref.watch(weekStartDayProvider);
    final secondary = Theme.of(context).textTheme.bodySmall?.color;
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('设置'),
        // flexibleSpace 的容器会挡住滚到导航栏下方的列表行点击，
        // 包一层 IgnorePointer：导航栏本身的按钮不受影响，
        // 滚到栏下的内容仍可点。
        flexibleSpace:
            IgnorePointer(child: NavGlassBackground(scrolled: _glass.scrolled)),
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
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_themeModeLabel(themeMode),
                        style: const TextStyle(fontSize: 15)),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right, size: 20, color: secondary),
                  ],
                ),
                onTap: () async {
                  final picked = await _showOptionSheet<ThemeMode>(
                    context: context,
                    title: '主题',
                    options: const [
                      ThemeMode.system,
                      ThemeMode.light,
                      ThemeMode.dark
                    ],
                    selected: themeMode,
                    label: _themeModeLabel,
                  );
                  if (picked != null) {
                    ref.read(themeModeProvider.notifier).setMode(picked);
                  }
                },
              ),
              _SettingsRow(
                icon: Icons.calendar_view_week_outlined,
                title: '每周起始日',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(weekStart == 1 ? '周一' : '周日',
                        style: const TextStyle(fontSize: 15)),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right, size: 20, color: secondary),
                  ],
                ),
                onTap: () async {
                  final picked = await _showOptionSheet<int>(
                    context: context,
                    title: '每周起始日',
                    options: const [0, 1],
                    selected: weekStart,
                    label: (v) => v == 1 ? '周一' : '周日',
                  );
                  if (picked != null) {
                    ref.read(weekStartDayProvider.notifier).setDay(picked);
                  }
                },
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
                onTap: () => pushPage(context, const SearchPage()),
              ),
              _SettingsRow(
                icon: Icons.bar_chart_outlined,
                title: '心情统计与年度心情图',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () => pushPage(context, const StatsPage()),
              ),
              _SettingsRow(
                icon: Icons.mail_outline,
                title: '时光胶囊',
                subtitle: '写一封给未来自己的信',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () => pushPage(context, const CapsulePage()),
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
                onTap: () => pushPage(context, const PluginManagerPage()),
              ),
            ],
          ),
          _section(context, '关于'),
          // 关于：一张卡片里三行——版本信息 + 查看新手引导 + 查看更多，
          // 图标盒子、字号、间距完全一致。
          _SettingsCard(
            children: [
              // 卡片头部整行（图标 + 名称 + 版本）都是日志导出的
              // 连点触发区，纵向内边距比普通行略大，点起来更稳。
              _SettingsRow(
                icon: Icons.calendar_month,
                title: 'Todays',
                subtitle: '版本 0.1.8\n数据默认只保存在本地，不上传。',
                verticalPadding: 14,
                onTap: _onAboutAppNameTap,
              ),
              _SettingsRow(
                icon: Icons.auto_stories_outlined,
                title: '查看新手引导',
                subtitle: '重新看一遍首次打开时的介绍',
                trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
                onTap: () => pushPage(
                  context,
                  OnboardingPage(
                    onDone: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                ),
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

String _themeModeLabel(ThemeMode mode) {
  switch (mode) {
    case ThemeMode.system:
      return '跟随系统';
    case ThemeMode.light:
      return '浅色';
    case ThemeMode.dark:
      return '深色';
  }
}

/// 底部选项单：整行点选，当前项打勾。替代 DropdownButton——
/// 下拉菜单走 Overlay，在本页曾出现白底弹窗、点不中的情况，
/// 底部弹窗不存在这个问题，点选区域也更大。
Future<T?> _showOptionSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required T selected,
  required String Function(T) label,
}) {
  final theme = Theme.of(context);
  final primary = theme.colorScheme.primary;
  // 玻璃底部弹出层：背后页面静止，单层模糊；圆角由 GlassPanel 提供。
  return showGlassBottomSheet<T>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w600)),
            ),
          ),
          for (final option in options)
            ListTile(
              title: Text(label(option), style: const TextStyle(fontSize: 16)),
              trailing:
                  option == selected ? Icon(Icons.check, color: primary) : null,
              onTap: () => Navigator.of(context).pop(option),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// 底部滚轮时间选择器：小时 0~23、分钟 0~59 两列滚轮 + 取消/确定。
/// 替代系统 showTimePicker——它的弹窗样式受主题影响大，
/// 曾出现纯白底、点不了的情况；这里全部用 App 主题色，不透明。
Future<TimeOfDay?> _showTimePickerSheet(
    BuildContext context, TimeOfDay initial) async {
  final theme = Theme.of(context);
  final hourController = FixedExtentScrollController(initialItem: initial.hour);
  final minuteController =
      FixedExtentScrollController(initialItem: initial.minute);
  int hour = initial.hour;
  int minute = initial.minute;
  try {
    // 玻璃底部弹出层：背后页面静止，单层模糊；圆角由 GlassPanel 提供。
    final result = await showGlassBottomSheet<TimeOfDay>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('提醒时间',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
              ),
              SizedBox(
                height: 180,
                child: Row(
                  children: [
                    Expanded(
                      child: ListWheelScrollView.useDelegate(
                        controller: hourController,
                        itemExtent: 44,
                        diameterRatio: 1.4,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: (i) =>
                            setSheetState(() => hour = i),
                        childDelegate: ListWheelChildBuilderDelegate(
                          builder: (context, index) {
                            if (index < 0 || index > 23) return null;
                            return Center(
                              child: Text('$index 时',
                                  style: TextStyle(
                                    fontSize: index == hour ? 20 : 16,
                                    fontWeight: index == hour
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: index == hour
                                        ? theme.colorScheme.primary
                                        : theme.textTheme.bodyLarge?.color,
                                  )),
                            );
                          },
                          childCount: 24,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListWheelScrollView.useDelegate(
                        controller: minuteController,
                        itemExtent: 44,
                        diameterRatio: 1.4,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: (i) =>
                            setSheetState(() => minute = i),
                        childDelegate: ListWheelChildBuilderDelegate(
                          builder: (context, index) {
                            if (index < 0 || index > 59) return null;
                            return Center(
                              child:
                                  Text('${index.toString().padLeft(2, '0')} 分',
                                      style: TextStyle(
                                        fontSize: index == minute ? 20 : 16,
                                        fontWeight: index == minute
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: index == minute
                                            ? theme.colorScheme.primary
                                            : theme.textTheme.bodyLarge?.color,
                                      )),
                            );
                          },
                          childCount: 60,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('取消'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context)
                            .pop(TimeOfDay(hour: hour, minute: minute)),
                        child: const Text('确定'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return result;
  } finally {
    hourController.dispose();
    minuteController.dispose();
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
    this.verticalPadding = 10,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// 行的纵向内边距；关于卡片头部需要更大的连点触发区时调大。
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: verticalPadding),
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
    try {
      final repo = ref.read(settingsRepositoryProvider);
      final enabled = await repo.get(SettingKeys.reminderEnabled);
      final time = await repo.get(SettingKeys.reminderTime);
      if (!mounted) return;
      setState(() {
        _enabled = enabled == 'true';
        _time = time ?? '20:00';
      });
    } catch (_) {
      // 读不到就保持默认关闭态；不能让加载失败把开关卡在占位行。
    }
    if (!mounted) return;
    setState(() => _loaded = true);
  }

  /// 先排程、成功了再写库：排程失败时返回失败原因（null 即成功），
  /// 调用方按原因给不同的提示，不要把所有失败都叫“授权失败”。
  ///
  /// 整个流程包 try/catch：排程本身不抛异常，但读/写设置库
  /// （Drift）可能抛——之前这里没有 catch，异常会直接从开关
  /// onChanged / 时间选择器的异步回调里逃出去，变成未处理异常
  /// （开关卡住、甚至闪退）。现在统一转成 schedulingFailed，
  /// 调用方回滚 UI 并提示用户重试。
  Future<ReminderScheduleResult?> _apply(bool enabled, String time) async {
    AppLogger.info('reminder', '设置页应用提醒变更：enabled=$enabled，time=$time');
    try {
      final repo = ref.read(settingsRepositoryProvider);
      if (enabled) {
        final text = await repo.get(SettingKeys.reminderText) ?? '';
        final result =
            await ReminderService.scheduleDaily(time: time, text: text);
        if (!result.ok) return result;
      } else {
        await ReminderService.cancelDaily();
      }
      await repo.set(SettingKeys.reminderEnabled, enabled.toString());
      await repo.set(SettingKeys.reminderTime, time);
      AppLogger.info('reminder', '设置页提醒变更已保存');
      return null;
    } catch (e, st) {
      AppLogger.error('reminder', '设置页应用提醒变更失败', e, st);
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.schedulingFailed);
    }
  }

  /// 排程失败：开关拨回去，按失败原因给不同的提示。
  /// 通知权限被拒 → 明确说是权限问题 + “去设置”按钮（打开系统
  /// 应用详情页）；排程本身异常 → 明确说是排程失败、与权限无关。
  Future<void> _fail(ReminderScheduleResult result) async {
    if (!mounted) return;
    setState(() => _enabled = false);
    if (result.failure ==
        ReminderScheduleFailure.notificationPermissionDenied) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('通知权限未开启，提醒弹不出来，请去设置里打开'),
          action: SnackBarAction(
            label: '去设置',
            onPressed: () => openAppSettings(),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('提醒排程失败，请重试（若反复失败请重启 App）')),
      );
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
              final failure = await _apply(v, _time);
              if (failure != null) await _fail(failure);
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
              final picked = await _showTimePickerSheet(
                context,
                TimeOfDay(
                  hour: int.tryParse(parts[0]) ?? 20,
                  minute: int.tryParse(parts[1]) ?? 0,
                ),
              );
              if (picked == null) return;
              final time =
                  '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
              setState(() => _time = time);
              final failure = await _apply(true, time);
              if (failure != null) await _fail(failure);
            },
          ),
        ],
        // 测试提醒：10 秒后发一条一次性提醒，走与每日提醒相同的
        // 闹钟 → 接收器 → 弹通知链路，点一下就能验证提醒通不通，
        // 不用等到第二天到点才知道。
        const Divider(indent: 56, height: 1),
        _SettingsRow(
          icon: Icons.notifications_active_outlined,
          title: '测试提醒',
          subtitle: '10 秒后发送一条测试提醒',
          trailing: Icon(Icons.chevron_right, size: 20, color: secondary),
          onTap: () async {
            AppLogger.info('reminder', '设置页点击测试提醒');
            final result = await ReminderService.sendTestReminder();
            AppLogger.info('reminder',
                '设置页测试提醒结果：ok=${result.ok}，failure=${result.failure}');
            if (!context.mounted) return;
            if (result.ok) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('测试提醒已安排，10 秒后留意通知')),
              );
            } else if (result.failure ==
                ReminderScheduleFailure.notificationPermissionDenied) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('通知权限未开启，测试提醒发不出去'),
                  action: SnackBarAction(
                    label: '去设置',
                    onPressed: () => openAppSettings(),
                  ),
                ),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('测试提醒发送失败，请重试')),
              );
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
    try {
      final service = AppLockService(ref.read(settingsRepositoryProvider));
      final enabled = await service.isEnabled;
      if (!mounted) return;
      setState(() => _enabled = enabled);
    } catch (_) {
      // 读不到就保持默认关闭态；不能让加载失败把开关卡在占位行。
    }
    if (!mounted) return;
    setState(() => _loaded = true);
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
    try {
      final service = AppLockService(ref.read(settingsRepositoryProvider));
      await service.setPin(pin);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('应用锁设置失败，请重试')),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _enabled = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('应用锁已开启')),
    );
  }

  Future<void> _disable() async {
    final confirm = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('关闭应用锁？'),
        content: const Text('关闭后打开 App 不再需要密码或生物识别。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final service = AppLockService(ref.read(settingsRepositoryProvider));
      await service.setEnabled(false);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('关闭失败，请重试')),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _enabled = false);
  }

  /// 整行可点：关着时点行弹出设 PIN，开着时点行确认关闭。
  /// 之前只有开关能点，行本身没接 onTap，容易被当成没反应。
  Future<void> _toggle() async {
    if (_enabled) {
      await _disable();
    } else {
      await _setPin();
    }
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
        onChanged: (_) => _toggle(),
      ),
      onTap: _toggle,
    );
  }
}
