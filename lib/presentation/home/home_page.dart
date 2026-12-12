import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/presentation/editor/editor_page.dart';
import 'package:todays/presentation/home/widgets/diary_card.dart';
import 'package:todays/presentation/home/widgets/mood_calendar.dart';
import 'package:todays/presentation/settings/settings_page.dart';
import 'package:todays/presentation/subscription/paywall_page.dart';

/// 首页：上方心情日历，下方日记列表，同一页面（需求文档 §五，不可颠倒）。
///
/// 布局比例：日历约 45%，日记约 55%；日记列表独立滚动，日历保持稳定。
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final selectedDate = ref.watch(selectedDateProvider);
    final month = ref.watch(visibleMonthProvider);
    final entriesAsync = ref.watch(entriesForSelectedDateProvider);
    final moodAsync = ref.watch(moodForSelectedDateProvider);

    return Scaffold(
      // 内容延伸到状态栏区域：顶部不留 SafeArea，品牌栏自己留出
      // 状态栏高度，背景（脚手架底色）透过透明状态栏显示。
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // ---- 顶部品牌栏 ----
            // 右侧留 8：设置图标字形右缘落在 20 基线上（8 内边距 +
            // 图标按钮 8 内边距 + 字形 12 内缩 = 20），与左侧文字对齐。
            Padding(
              padding: EdgeInsets.fromLTRB(AppTheme.paddingPage,
                  MediaQuery.paddingOf(context).top + 8, 8, 4),
              child: Row(
                children: [
                  Text('Todays', style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.calendar_today_outlined),
                    tooltip: s.backToToday,
                    onPressed: () {
                      final today = DateUtils2.dayOnly(DateTime.now());
                      ref.read(selectedDateProvider.notifier).state = today;
                      ref.read(visibleMonthProvider.notifier).state =
                          DateTime(today.year, today.month, 1);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.settings_outlined),
                    tooltip: s.settings,
                    onPressed: () {
                      pushPage(context, const SettingsPage());
                    },
                  ),
                ],
              ),
            ),
            // ---- 订阅状态横幅：只读时常驻提示，试用剩 ≤2 天时提醒 ----
            const _SubscriptionBanner(),
            // ---- 上半部分：心情日历（去掉外层盒子背景，直接平铺在页面背景上） ----
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.paddingPage),
              child: MoodCalendar(
                month: month,
                selectedDate: selectedDate,
                onMonthChanged: (m) {
                  ref.read(visibleMonthProvider.notifier).state = m;
                },
                onDateSelected: (d) {
                  ref.read(selectedDateProvider.notifier).state = d;
                  final m = DateTime(d.year, d.month, 1);
                  if (m != ref.read(visibleMonthProvider)) {
                    ref.read(visibleMonthProvider.notifier).state = m;
                  }
                },
              ),
            ),
            // ---- 下半部分：日记区域 ----
            _DayHeader(
              date: selectedDate,
              moodAsync: moodAsync,
              countAsync: entriesAsync,
            ),
            Expanded(
              child: entriesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text(s.loadFailed(e))),
                data: (entries) {
                  if (entries.isEmpty) {
                    return const _EmptyState();
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: EntranceItem(
                          itemKey: 'diary-${entry.id}',
                          child: DiaryCard(entry: entry),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      // ---- 右下角悬浮新增按钮（按下时轻微缩小，给触感反馈） ----
      floatingActionButton: _ScaleFab(
        onPressed: () async {
          // 只读模式：写新日记锁定，弹付费墙。
          if (!await guardWrite(context)) return;
          if (!context.mounted) return;
          await pushPage(
            context,
            EditorPage(initialDate: selectedDate),
          );
          refreshHome(ref);
        },
      ),
    );
  }
}

/// 悬浮新增按钮：按下时轻微缩小（0.92），松开回弹，给触感反馈。
class _ScaleFab extends StatefulWidget {
  const _ScaleFab({required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<_ScaleFab> createState() => _ScaleFabState();
}

class _ScaleFabState extends State<_ScaleFab> {
  double _scale = 1.0;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => _scale = 0.92),
      onTapUp: (_) => setState(() => _scale = 1.0),
      onTapCancel: () => setState(() => _scale = 1.0),
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        // 玻璃外壳 + 半透明主色：列表从按钮背后滑过时透出轻微模糊。
        child: GlassFabShell(
          child: FloatingActionButton(
            onPressed: widget.onPressed,
            tooltip: s.writeDiary,
            backgroundColor:
                Theme.of(context).colorScheme.primary.withOpacity(0.86),
            highlightElevation: 0,
            child: const Icon(Icons.add),
          ),
        ),
      ),
    );
  }
}

/// 选中日期的头部：日期、星期、当天主要心情、日记数量。
class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.date,
    required this.moodAsync,
    required this.countAsync,
  });

  final DateTime date;
  final AsyncValue<dynamic> moodAsync;
  final AsyncValue<dynamic> countAsync;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final mood = moodAsync.valueOrNull;
    final moodDef = mood == null ? null : Moods.byId(mood.moodTypeId as String);
    final count = countAsync.valueOrNull?.length ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Row(
        children: [
          Text(
            s.formatFull(date),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(width: 8),
          Text(s.weekdayName(date),
              style: Theme.of(context).textTheme.bodySmall),
          const Spacer(),
          if (moodDef != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: moodDef.color.withOpacity(0.18),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: moodDef.color.withOpacity(0.35)),
              ),
              child: Text(s.moodName(moodDef.id),
                  style: TextStyle(color: moodDef.color, fontSize: 13)),
            ),
          const SizedBox(width: 8),
          Text(s.diaryCount(count),
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// 空状态：「今天还没有留下文字，写下此刻的想法吧。」
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.edit_note_outlined,
                size: 48, color: Theme.of(context).textTheme.bodySmall?.color),
            const SizedBox(height: 16),
            Text(
              s.noDiaryToday,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// 订阅状态横幅：只读模式常驻提示订阅恢复；试用剩 ≤2 天时
/// 提醒。试用充足/已订阅/开发者模式不显示，不打扰记录。
class _SubscriptionBanner extends ConsumerWidget {
  const _SubscriptionBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final entitlement = ref.watch(entitlementProvider);
    final String? text;
    if (entitlement.status == EntitlementStatus.notStarted &&
        !entitlement.developerMode) {
      text = s.trialNotActivatedBanner;
    } else if (entitlement.isReadOnly) {
      text = s.readOnlyBanner;
    } else if (entitlement.status == EntitlementStatus.trial &&
        !entitlement.developerMode &&
        entitlement.trialDaysLeft(DateTime.now()) <= 2) {
      text = s.trialEndingBanner(entitlement.trialDaysLeft(DateTime.now()));
    } else {
      text = null;
    }
    if (text == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppTheme.paddingPage, 4, AppTheme.paddingPage, 8),
      child: PlainCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        onTap: () => showPaywall(context),
        child: Row(
          children: [
            Icon(Icons.workspace_premium_outlined,
                size: AppTheme.iconGlyphSize, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w500)),
            ),
            Text(
              entitlement.status == EntitlementStatus.notStarted &&
                      !entitlement.developerMode
                  ? s.goActivate
                  : s.viewSubscription,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
