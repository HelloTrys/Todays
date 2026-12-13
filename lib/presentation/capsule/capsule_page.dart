import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/theme/motion.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/subscription/paywall_page.dart';

/// 时光胶囊页：写一封给未来自己的信，到达开启日期才能查看。
class CapsulePage extends ConsumerStatefulWidget {
  const CapsulePage({super.key});

  @override
  ConsumerState<CapsulePage> createState() => _CapsulePageState();
}

class _CapsulePageState extends ConsumerState<CapsulePage> {
  List<TimeCapsule>? _capsules;

  /// 导航栏玻璃开关：ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  @override
  void dispose() {
    _glass.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(capsuleRepositoryProvider);
    final list = await repo.getAllCapsules();
    if (mounted) setState(() => _capsules = list);
  }

  Future<void> _create() async {
    // 只读模式：写时光胶囊锁定，弹付费墙（查看已有胶囊不受影响）。
    if (!await guardWrite(context)) return;
    if (!mounted) return;
    final s = AppStrings.of(context);
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    var openDate = DateTime.now().add(const Duration(days: 365));
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(s.writeLetter),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: InputDecoration(hintText: s.letterTitleOptional),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  decoration: InputDecoration(hintText: s.letterBodyHint),
                  maxLines: 6,
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.openDate),
                  subtitle: Text(s.formatFull(openDate)),
                  trailing: Icon(
                    Icons.chevron_right,
                    size: AppTheme.settingsChevronSize,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: openDate,
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setDialogState(
                          () => openDate = DateUtils2.dayOnly(picked));
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(s.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(s.seal),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    if (contentController.text.trim().isEmpty) return;
    final repo = ref.read(capsuleRepositoryProvider);
    await repo.createCapsule(
      title: titleController.text.trim(),
      content: contentController.text.trim(),
      openDate: openDate,
    );
    await _load();
  }

  Future<void> _open(TimeCapsule capsule) async {
    final s = AppStrings.of(context);
    if (!capsule.canOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.capsuleNotYet(s.formatFull(capsule.openDate))),
        ),
      );
      return;
    }
    final repo = ref.read(capsuleRepositoryProvider);
    await repo.markOpened(capsule.id);
    await _load();
    if (!mounted) return;
    await showAppDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(capsule.title.isEmpty ? s.letterToFuture : capsule.title),
        content: Text(capsule.content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.putAway),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final capsules = _capsules;
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(s.capsule),
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
      ),
      body: capsules == null
          ? const RowListSkeleton()
          : capsules.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: Text(
                      s.capsuleEmpty,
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
                  itemCount: capsules.length,
                  itemBuilder: (context, index) {
                    final capsule = capsules[index];
                    final locked = !capsule.canOpen;
                    // 滚动列表里的卡片：不透明纯色面，无 BackdropFilter。
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: EntranceItem(
                        itemKey: 'capsule-$index',
                        index: index,
                        child: PlainCard(
                        child: ListTile(
                          // 卡片内 ListTile 保留 16 内边距，与日记卡片一致。
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: AppTheme.paddingCard),
                          leading: IconBox(
                            icon: locked
                                ? Icons.lock_outline
                                : Icons.mail_outline,
                          ),
                          title: Text(capsule.title.isEmpty
                              ? s.letterToFuture
                              : capsule.title),
                          subtitle: Text(
                            locked
                                ? s.capsuleOpenDate(
                                    s.formatFull(capsule.openDate))
                                : s.capsuleReady,
                          ),
                          trailing: capsule.isOpened
                              ? SizedBox(
                                  height: AppTheme.settingsTrailingHeight,
                                  child: Center(
                                    child: Text(
                                      s.read,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.color,
                                      ),
                                    ),
                                  ),
                                )
                              : null,
                          onTap: () => _open(capsule),
                          onLongPress: () async {
                            final confirmed = await showAppDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text(s.deleteLetterTitle),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                    child: Text(s.cancel),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(true),
                                    child: Text(s.delete),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true) {
                              await ref
                                  .read(capsuleRepositoryProvider)
                                  .deleteCapsule(capsule.id);
                              await _load();
                            }
                          },
                        ),
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: GlassFabShell(
        child: FloatingActionButton(
          onPressed: _create,
          tooltip: AppStrings.of(context).writeLetterFab,
          backgroundColor:
              Theme.of(context).colorScheme.primary.withOpacity(0.86),
          highlightElevation: 0,
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}
