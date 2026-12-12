import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/infrastructure/backup/backup_service.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/system/app_settings_opener.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/presentation/capsule/capsule_page.dart';
import 'package:todays/presentation/onboarding/onboarding_page.dart';
import 'package:todays/presentation/search/search_page.dart';
import 'package:todays/presentation/settings/plugin_manager_page.dart';
import 'package:todays/presentation/stats/stats_page.dart';
import 'package:todays/presentation/subscription/paywall_page.dart';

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
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (!_logExportTaps.registerTap()) {
      final remaining = _logExportTaps.requiredTaps - _logExportTaps.count;
      if (_logExportTaps.count >= 3) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(s.logExportTapMore(remaining)),
              duration: const Duration(milliseconds: 900),
            ),
          );
      }
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.openingLogExport),
          duration: const Duration(seconds: 2),
        ),
      );
    final result = await exportLogsToUserChosenFile();
    if (!mounted) return;
    final message = switch (result) {
      LogExportResult.saved => s.logSaved,
      LogExportResult.cancelled => s.logExportCancelled,
      LogExportResult.failed => s.logExportFailed,
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message)),
      );
  }

  /// 隐藏开发者模式开关：长按关于卡片头部（Todays 行）切换。
  /// 开启后权益视为已订阅，用户本人测试不会被只读锁在外面；
  /// 与连点 6 次导出日志互不冲突（长按不计入连点）。
  Future<void> _toggleDeveloperMode() async {
    final s = AppStrings.of(context);
    final on =
        await ref.read(entitlementProvider.notifier).toggleDeveloperMode();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(on ? s.developerModeEnabled : s.developerModeDisabled),
        ),
      );
  }

  @override
  void dispose() {
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final weekStart = ref.watch(weekStartDayProvider);
    final locale = ref.watch(localeProvider);
    final language = locale?.languageCode ?? 'system';
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(s.settings),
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
          _section(context, s.subscriptionSection),
          _SettingsCard(
            children: [
              _SubscriptionTile(),
            ],
          ),
          _section(context, s.appearance),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.palette_outlined,
                title: s.theme,
                subtitle: s.themeSubtitle,
                trailing:
                    _SettingsValueChevron(value: _themeModeLabel(s, themeMode)),
                onTap: () async {
                  final picked = await _showOptionSheet<ThemeMode>(
                    context: context,
                    title: s.theme,
                    options: const [
                      ThemeMode.system,
                      ThemeMode.light,
                      ThemeMode.dark
                    ],
                    selected: themeMode,
                    label: (mode) => _themeModeLabel(s, mode),
                  );
                  if (picked != null) {
                    ref.read(themeModeProvider.notifier).setMode(picked);
                  }
                },
              ),
              _SettingsRow(
                icon: Icons.language_outlined,
                title: s.language,
                subtitle: s.languageSubtitle,
                trailing: _SettingsValueChevron(
                  value: switch (language) {
                    'zh' => '简体中文',
                    'en' => 'English',
                    _ => s.followSystem,
                  },
                ),
                onTap: () async {
                  final picked = await _showOptionSheet<String>(
                    context: context,
                    title: s.language,
                    options: const ['system', 'zh', 'en'],
                    selected: language,
                    label: (v) => switch (v) {
                      'zh' => '简体中文',
                      'en' => 'English',
                      _ => s.followSystem,
                    },
                  );
                  if (picked != null) {
                    ref.read(localeProvider.notifier).setLanguage(picked);
                  }
                },
              ),
              _SettingsRow(
                icon: Icons.calendar_view_week_outlined,
                title: s.weekStartDay,
                subtitle: s.weekStartSubtitle,
                trailing: _SettingsValueChevron(
                    value: weekStart == 1 ? s.monday : s.sunday),
                onTap: () async {
                  final picked = await _showOptionSheet<int>(
                    context: context,
                    title: s.weekStartDay,
                    options: const [0, 1],
                    selected: weekStart,
                    label: (v) => v == 1 ? s.monday : s.sunday,
                  );
                  if (picked != null) {
                    ref.read(weekStartDayProvider.notifier).setDay(picked);
                  }
                },
              ),
            ],
          ),
          _section(context, s.records),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.search,
                title: s.searchDiary,
                subtitle: s.searchDiarySubtitle,
                trailing: const _SettingsValueChevron(),
                onTap: () => pushPage(context, const SearchPage()),
              ),
              _SettingsRow(
                icon: Icons.bar_chart_outlined,
                title: s.moodStatsEntry,
                subtitle: s.moodStatsSubtitle,
                trailing: const _SettingsValueChevron(),
                onTap: () => pushPage(context, const StatsPage()),
              ),
              _SettingsRow(
                icon: Icons.mail_outline,
                title: s.capsule,
                subtitle: s.capsuleSubtitle,
                trailing: const _SettingsValueChevron(),
                onTap: () => pushPage(context, const CapsulePage()),
              ),
            ],
          ),
          _section(context, s.reminderAndPrivacy),
          _SettingsCard(
            children: [
              _ReminderTile(),
              _AppLockTile(),
            ],
          ),
          _section(context, s.data),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.backup_outlined,
                title: s.exportBackup,
                subtitle: s.exportBackupSubtitle,
                trailing: const _SettingsValueChevron(),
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
                title: s.restoreBackup,
                subtitle: s.restoreBackupSubtitle,
                trailing: const _SettingsValueChevron(),
                onTap: () async {
                  // 只读模式：恢复备份是写入，锁定（导出不受影响）。
                  if (!await guardWrite(context)) return;
                  if (!context.mounted) return;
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
                        SnackBar(content: Text(s.restoredCount(count))),
                      );
                    }
                    refreshHome(ref);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(s.restoreFailed(e))),
                      );
                    }
                  }
                },
              ),
            ],
          ),
          _section(context, s.extensions),
          _SettingsCard(
            children: [
              _SettingsRow(
                icon: Icons.extension_outlined,
                title: s.pluginManager,
                subtitle: s.pluginManagerSubtitle,
                trailing: const _SettingsValueChevron(),
                onTap: () async {
                  // 只读模式：插件锁定，弹付费墙。
                  if (!await guardWrite(context)) return;
                  if (!context.mounted) return;
                  pushPage(context, const PluginManagerPage());
                },
              ),
            ],
          ),
          _section(context, s.about),
          // 关于：一张卡片四行——版本、联系我们、查看更多、
          // 查看新手引导；图标盒子、字号、间距完全一致。
          _SettingsCard(
            children: [
              // 卡片头部整行（图标 + 名称 + 版本）都是日志导出的
              // 连点触发区，纵向内边距比普通行略大，点起来更稳。
              _SettingsRow(
                icon: Icons.calendar_month,
                title: 'Todays',
                subtitle: s.aboutVersion('0.1.15'),
                onTap: _onAboutAppNameTap,
                // 长按切换开发者模式（隐藏开关，见 _toggleDeveloperMode）。
                onLongPress: _toggleDeveloperMode,
              ),
              _SettingsRow(
                icon: Icons.mail_outline,
                title: s.contactUs,
                subtitle: s.contactUsSubtitle,
                trailing: const _SettingsValueChevron(),
                onTap: () async {
                  // 直接打开系统邮件应用撰写反馈邮件；
                  // 无邮件应用时友好提示，不崩溃。
                  final uri = Uri(
                    scheme: 'mailto',
                    path: 'info@kusteo.com',
                    queryParameters: {'subject': s.contactEmailSubject},
                  );
                  var ok = false;
                  try {
                    ok = await launchUrl(uri,
                        mode: LaunchMode.externalApplication);
                  } catch (_) {
                    ok = false;
                  }
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.openMailFailed)),
                    );
                  }
                },
              ),
              _SettingsRow(
                icon: Icons.open_in_browser_outlined,
                title: s.viewMore,
                // 副标题只写说明，不把网址原文写在下面；
                // 点击直接打开官网。
                subtitle: s.viewMoreSubtitle,
                trailing: const _SettingsValueChevron(),
                onTap: () async {
                  final uri = Uri.parse('https://projects.kusteo.com/todays');
                  var ok = false;
                  try {
                    ok = await launchUrl(uri,
                        mode: LaunchMode.externalApplication);
                  } catch (_) {
                    ok = false;
                  }
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.openLinkFailed)),
                    );
                  }
                },
              ),
              _SettingsRow(
                icon: Icons.auto_stories_outlined,
                title: s.viewOnboarding,
                subtitle: s.viewOnboardingSubtitle,
                trailing: const _SettingsValueChevron(),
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

String _themeModeLabel(AppStrings s, ThemeMode mode) {
  switch (mode) {
    case ThemeMode.system:
      return s.followSystem;
    case ThemeMode.light:
      return s.light;
    case ThemeMode.dark:
      return s.dark;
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
              selected: option == selected,
              selectedTileColor: primary.withOpacity(
                  theme.brightness == Brightness.dark ? 0.18 : 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              title: Text(label(option)),
              trailing: SizedBox(
                width: 24,
                height: AppTheme.settingsTrailingHeight,
                child: option == selected
                    ? Icon(Icons.check,
                        size: AppTheme.iconGlyphSize, color: primary)
                    : null,
              ),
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
  final s = AppStrings.of(context);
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(s.reminderTime,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600)),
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
                              child: Text(s.hourLabel(index),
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
                              child: Text(s.minuteLabel(index),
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
                        child: Text(s.cancel),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context)
                            .pop(TimeOfDay(hour: hour, minute: minute)),
                        child: Text(s.confirm),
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
    this.onLongPress,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(minHeight: AppTheme.settingsRowMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: AppTheme.settingsRowVerticalPadding,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IconBox(icon: icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
                SizedBox(
                  height: AppTheme.settingsTrailingHeight,
                  child: Center(child: trailing),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 设置行右侧“当前值 + 箭头”统一规格：值 15 号次级色，
/// 与 20 号箭头间距 2，整体在 44 高区域内居中。
class _SettingsValueChevron extends StatelessWidget {
  const _SettingsValueChevron({this.value});

  final String? value;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).textTheme.bodySmall?.color;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (value != null) ...[
          Text(
            value!,
            style: TextStyle(fontSize: 15, color: secondary),
          ),
          const SizedBox(width: 2),
        ],
        Icon(
          Icons.chevron_right,
          size: AppTheme.settingsChevronSize,
          color: secondary,
        ),
      ],
    );
  }
}

/// 设置行右侧开关统一占位：52×44，开关本体居中，
/// 与箭头、状态按钮共用同一垂直中心线。
class _SettingsSwitch extends StatelessWidget {
  const _SettingsSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: AppTheme.settingsTrailingHeight,
      child: Center(
        child: Switch(value: value, onChanged: onChanged),
      ),
    );
  }
}

/// 设置行内紧凑按钮：高 36、圆角 12、最小宽 64，
/// 不撑高 64 的设置行。
class _SettingsActionButton extends StatelessWidget {
  const _SettingsActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppTheme.compactButtonHeight,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, AppTheme.compactButtonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.compactButtonRadius),
          ),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(label),
      ),
    );
  }
}

/// 已开启状态的右侧标识：18 号对勾 + 14 号主色文字。
class _SettingsEnabledBadge extends StatelessWidget {
  const _SettingsEnabledBadge();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.check_circle_outline, size: 18, color: primary),
        const SizedBox(width: 4),
        Text(
          s.enabled,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: primary,
          ),
        ),
      ],
    );
  }
}

/// 每日提醒开关与时间设置。
class _ReminderTile extends ConsumerStatefulWidget {
  @override
  ConsumerState<_ReminderTile> createState() => _ReminderTileState();
}

class _ReminderTileState extends ConsumerState<_ReminderTile>
    with WidgetsBindingObserver {
  bool _enabled = false;
  String _time = '20:00';
  bool _loaded = false;
  ReminderPermissionStatus? _permissionStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _refreshPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 从系统“闹钟与提醒”/电池优化页返回时刷新状态；精确闹钟
      // 刚被开启则立即按精确模式重排，不用用户再拨一次开关。
      _refreshPermissionStatus(rescheduleIfExactGranted: true);
    }
  }

  Future<void> _refreshPermissionStatus({
    bool rescheduleIfExactGranted = false,
  }) async {
    final previous = _permissionStatus;
    final status = await getReminderPermissionStatus();
    if (!mounted) return;
    setState(() => _permissionStatus = status);
    final exactJustGranted = previous?.exactAlarmsGranted == false &&
        status?.exactAlarmsGranted == true;
    if (!rescheduleIfExactGranted || !exactJustGranted || !_enabled) return;
    AppLogger.info('reminder', '精确闹钟已开启，设置页自动按精确模式重排每日提醒');
    final failure = await _apply(true, _time);
    if (!mounted) return;
    if (failure != null) {
      await _fail(failure);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).exactAlarmRescheduled)),
      );
    }
  }

  Future<void> _openPermissionSettings(
    Future<bool> Function() opener,
    String failureMessage,
  ) async {
    final ok = await opener();
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(failureMessage)),
    );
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
    final s = AppStrings.of(context);
    setState(() => _enabled = false);
    if (result.failure ==
        ReminderScheduleFailure.notificationPermissionDenied) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.notificationPermissionOff),
          action: SnackBarAction(
            label: s.goSettings,
            onPressed: () => openAppSettings(),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.reminderScheduleFailed)),
      );
    }
  }

  /// 自定义通知表单：标题可选、正文必填，可立即发送（3 秒后）
  /// 或选时间定时发送。走与每日提醒同一通知链路；日志只记长度。
  Future<void> _showCustomNotificationSheet() async {
    // 只读模式：自定义通知锁定，弹付费墙（每日提醒不受影响）。
    if (!await guardWrite(context)) return;
    if (!mounted) return;
    AppLogger.info('reminder', '设置页打开自定义通知');
    final sent = await showGlassBottomSheet<({bool immediate, DateTime? at})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CustomNotificationSheet(),
    );
    if (!mounted || sent == null) return;
    final s = AppStrings.of(context);
    String formatTime(DateTime at) => '${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    final message = sent.immediate
        ? s.customNotifScheduledNow
        : s.customNotifScheduledAt(
            '${sent.at!.day == DateTime.now().day ? s.today : s.tomorrow} '
            '${formatTime(sent.at!)}',
          );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (!_loaded) {
      return _SettingsRow(
        icon: Icons.notifications_outlined,
        title: s.dailyReminder,
        subtitle: s.dailyReminderOffSubtitle,
      );
    }
    return Column(
      children: [
        _SettingsRow(
          icon: Icons.notifications_outlined,
          title: s.dailyReminder,
          subtitle: _enabled
              ? s.dailyReminderSubtitle(_time)
              : s.dailyReminderOffSubtitle,
          trailing: _SettingsSwitch(
            value: _enabled,
            onChanged: (v) async {
              setState(() => _enabled = v);
              final failure = await _apply(v, _time);
              await _refreshPermissionStatus();
              if (failure != null) await _fail(failure);
            },
          ),
        ),
        if (_enabled) ...[
          const Divider(indent: 56, height: 1),
          _SettingsRow(
            icon: Icons.access_time,
            title: s.reminderTime,
            subtitle: s.reminderTimeSubtitle,
            trailing: _SettingsValueChevron(value: _time),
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
              await _refreshPermissionStatus();
              if (failure != null) await _fail(failure);
            },
          ),
        ],
        // 自定义通知：用户写标题和正文，立即或定时发一条通知，
        // 走与每日提醒相同的闹钟 → 接收器 → 弹通知链路。
        const Divider(indent: 56, height: 1),
        _SettingsRow(
          icon: Icons.notifications_active_outlined,
          title: s.customNotification,
          subtitle: s.customNotificationSubtitle,
          trailing: const _SettingsValueChevron(),
          onTap: _showCustomNotificationSheet,
        ),
        if (_permissionStatus != null) ...[
          const Divider(indent: 56, height: 1),
          _SettingsRow(
            icon: Icons.alarm_on_outlined,
            title: s.exactAlarm,
            subtitle: _permissionStatus!.exactAlarmsGranted
                ? s.exactAlarmOn
                : s.exactAlarmOff,
            trailing: _permissionStatus!.exactAlarmsGranted
                ? const _SettingsEnabledBadge()
                : _SettingsActionButton(
                    label: s.goEnable,
                    onPressed: () => _openPermissionSettings(
                      openExactAlarmSettings,
                      s.exactAlarmOpenFailed,
                    ),
                  ),
            onTap: _permissionStatus!.exactAlarmsGranted
                ? null
                : () => _openPermissionSettings(
                      openExactAlarmSettings,
                      s.exactAlarmOpenFailed,
                    ),
          ),
          const Divider(indent: 56, height: 1),
          _SettingsRow(
            icon: Icons.battery_saver_outlined,
            title: s.batteryOptimization,
            subtitle: _permissionStatus!.batteryOptimizationIgnored
                ? s.batteryExempt
                : s.batteryNotExempt,
            trailing: _permissionStatus!.batteryOptimizationIgnored
                ? const _SettingsEnabledBadge()
                : _SettingsActionButton(
                    label: s.goEnable,
                    onPressed: () => _openPermissionSettings(
                      openBatteryOptimizationSettings,
                      s.batteryOpenFailed,
                    ),
                  ),
            onTap: _permissionStatus!.batteryOptimizationIgnored
                ? null
                : () => _openPermissionSettings(
                      openBatteryOptimizationSettings,
                      s.batteryOpenFailed,
                    ),
          ),
        ],
      ],
    );
  }
}

/// 自定义通知底部表单。输入控制器由本 State 持有并在 State
/// dispose 时释放，避免弹窗退场动画未结束就提前 dispose。
class _CustomNotificationSheet extends StatefulWidget {
  const _CustomNotificationSheet();

  @override
  State<_CustomNotificationSheet> createState() =>
      _CustomNotificationSheetState();
}

class _CustomNotificationSheetState extends State<_CustomNotificationSheet> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  bool _immediate = true;
  late TimeOfDay _selectedTime;
  String? _errorText;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _selectedTime = TimeOfDay.fromDateTime(
      DateTime.now().add(const Duration(minutes: 5)),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  String _formatTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  Future<void> _send() async {
    final s = AppStrings.of(context);
    final body = _bodyController.text.trim();
    if (body.isEmpty) {
      setState(() => _errorText = s.writeNotifContentFirst);
      return;
    }
    setState(() {
      _sending = true;
      _errorText = null;
    });
    final at = _immediate
        ? null
        : ReminderService.nextOneOffTime(
            hour: _selectedTime.hour,
            minute: _selectedTime.minute,
            now: DateTime.now(),
          );
    final result = await ReminderService.sendCustomNotification(
      title: _titleController.text,
      body: body,
      scheduledAt: at,
    );
    AppLogger.info(
      'reminder',
      '设置页自定义通知结果：ok=${result.ok}，failure=${result.failure}，'
          'mode=${result.mode?.logName}，immediate=$_immediate',
    );
    if (!mounted) return;
    if (result.ok) {
      Navigator.of(context).pop((immediate: _immediate, at: at));
      return;
    }
    setState(() {
      _sending = false;
      _errorText =
          result.failure == ReminderScheduleFailure.notificationPermissionDenied
              ? s.notifPermissionOffShort
              : s.notifSendFailed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final target = ReminderService.nextOneOffTime(
      hour: _selectedTime.hour,
      minute: _selectedTime.minute,
      now: DateTime.now(),
    );
    final targetLabel =
        '${target.day == DateTime.now().day ? s.today : s.tomorrow} '
        '${_formatTime(_selectedTime)}';
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.customNotification,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              s.customNotificationSheetSubtitle,
              style: TextStyle(
                fontSize: 13,
                color: theme.textTheme.bodySmall?.color,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              maxLength: 40,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: s.notifTitleOptional,
                hintText: s.notifTitleHint,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bodyController,
              maxLength: 200,
              minLines: 3,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                labelText: s.notifBody,
                hintText: s.notifBodyHint,
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: AppTheme.settingsTrailingHeight,
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.bolt_outlined, size: 18),
                    label: Text(s.sendNow),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.schedule_outlined, size: 18),
                    label: Text(s.sendScheduled),
                  ),
                ],
                selected: {_immediate},
                onSelectionChanged: _sending
                    ? null
                    : (selection) => setState(() {
                          _immediate = selection.first;
                          _errorText = null;
                        }),
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(
                    64,
                    AppTheme.settingsTrailingHeight,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(AppTheme.compactButtonRadius),
                  ),
                ),
              ),
            ),
            if (!_immediate) ...[
              const SizedBox(height: 4),
              _SettingsRow(
                icon: Icons.access_time,
                title: s.notificationTime,
                subtitle: targetLabel,
                trailing:
                    _SettingsValueChevron(value: _formatTime(_selectedTime)),
                onTap: _sending
                    ? null
                    : () async {
                        final picked = await _showTimePickerSheet(
                          context,
                          _selectedTime,
                        );
                        if (picked == null || !mounted) return;
                        setState(() => _selectedTime = picked);
                      },
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                        _sending ? null : () => Navigator.of(context).pop(),
                    child: Text(s.cancel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _sending ? null : _send,
                    child: Text(_sending ? s.sending : s.sendNotification),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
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
    final s = AppStrings.of(context);
    final controller = TextEditingController();
    final pin = await showAppDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.setAppPin),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: InputDecoration(hintText: s.pinLengthHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(s.confirm),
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
        SnackBar(content: Text(s.appLockSetupFailed)),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _enabled = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.appLockEnabled)),
    );
  }

  Future<void> _disable() async {
    final s = AppStrings.of(context);
    final confirm = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.disableAppLockTitle),
        content: Text(s.disableAppLockBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(s.disable),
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
        SnackBar(content: Text(s.disableFailed)),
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
    final s = AppStrings.of(context);
    if (!_loaded) {
      return _SettingsRow(
        icon: Icons.lock_outline,
        title: s.appLock,
        subtitle: s.appLockSubtitle,
      );
    }
    return _SettingsRow(
      icon: Icons.lock_outline,
      title: s.appLock,
      subtitle: s.appLockSubtitle,
      trailing: _SettingsSwitch(
        value: _enabled,
        onChanged: (_) => _toggle(),
      ),
      onTap: _toggle,
    );
  }
}

/// 订阅状态行：试用剩余天数 / 已订阅到期 / 只读提示，
/// 点进去是付费墙（订阅、恢复购买）。开发者模式开启时明示。
class _SubscriptionTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final entitlement = ref.watch(entitlementProvider);
    final String subtitle;
    if (entitlement.developerMode) {
      subtitle = s.developerModeOn;
    } else {
      subtitle = switch (entitlement.status) {
        EntitlementStatus.trial =>
          s.trialDaysLeft(entitlement.trialDaysLeft(DateTime.now())),
        EntitlementStatus.subscribed =>
          entitlement.subscriptionExpiresAt == null
              ? s.subscribedSubtitle
              : s.subscriptionExpiresOn(
                  s.formatFull(entitlement.subscriptionExpiresAt!.toLocal())),
        EntitlementStatus.expiredReadOnly => s.readOnlyBanner,
        EntitlementStatus.notStarted => s.trialNotActivatedSubtitle,
      };
    }
    return _SettingsRow(
      icon: Icons.workspace_premium_outlined,
      title: s.subscription,
      subtitle: subtitle,
      trailing: const _SettingsValueChevron(),
      onTap: () => showPaywall(context),
    );
  }
}
