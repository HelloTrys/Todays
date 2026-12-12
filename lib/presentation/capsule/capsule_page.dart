import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/domain/entities/mood_and_more.dart';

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
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    var openDate = DateTime.now().add(const Duration(days: 365));
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('写一封给未来的信'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(hintText: '标题（可选）'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  decoration: const InputDecoration(hintText: '想对未来的自己说…'),
                  maxLines: 6,
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('开启日期'),
                  subtitle: Text(DateUtils2.formatFull(openDate)),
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
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('封存'),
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
    if (!capsule.canOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('还没到开启日期（${DateUtils2.formatFull(capsule.openDate)}），再等等吧'),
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
        title: Text(capsule.title.isEmpty ? '给未来的信' : capsule.title),
        content: Text(capsule.content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('收好'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final capsules = _capsules;
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('时光胶囊'),
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
      ),
      body: capsules == null
          ? const Center(child: CircularProgressIndicator())
          : capsules.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 48),
                    child: Text(
                      '还没有时光胶囊。\n写一封信给未来的自己吧。',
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
                          title: Text(
                              capsule.title.isEmpty ? '给未来的信' : capsule.title),
                          subtitle: Text(
                            locked
                                ? '开启日期：${DateUtils2.formatFull(capsule.openDate)}'
                                : '可以开启了',
                          ),
                          trailing: capsule.isOpened
                              ? SizedBox(
                                  height: AppTheme.settingsTrailingHeight,
                                  child: Center(
                                    child: Text(
                                      '已读',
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
                                title: const Text('删除这封信？'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(false),
                                    child: const Text('取消'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(context).pop(true),
                                    child: const Text('删除'),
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
                    );
                  },
                ),
      floatingActionButton: GlassFabShell(
        child: FloatingActionButton(
          onPressed: _create,
          tooltip: '写一封信',
          backgroundColor:
              Theme.of(context).colorScheme.primary.withOpacity(0.86),
          highlightElevation: 0,
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}
