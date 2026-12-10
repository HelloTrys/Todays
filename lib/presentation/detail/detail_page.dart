import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/utils/date_utils.dart';
import 'package:todays/presentation/editor/editor_page.dart';

/// 日记详情页：完整内容、图片大图查看、编辑、删除（二次确认）。
class DetailPage extends ConsumerStatefulWidget {
  const DetailPage({super.key, required this.entryId});

  final int entryId;

  @override
  ConsumerState<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends ConsumerState<DetailPage> {
  /// 导航栏玻璃开关：ListView 滚动越过阈值后才挂载 BackdropFilter。
  final _glass = ScrollGlass();

  /// 「2026年12月8日 20:30」格式：之前直接 toString 会露出微秒。
  static String _formatDateTime(DateTime dt) =>
      '${dt.year}年${dt.month}月${dt.day}日 '
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 按 id 直查，不依赖首页当前选中日期（从搜索页进入也能找到）。
    final entryAsync = ref.watch(entryByIdProvider(widget.entryId));
    return Scaffold(
      // 透明 AppBar：内容延伸到状态栏区域，工具栏下方才开始排布。
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        flexibleSpace: NavGlassBackground(scrolled: _glass.scrolled),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: '编辑',
            onPressed: () async {
              final entry = entryAsync.valueOrNull;
              if (entry == null) return;
              await pushPage(
                context,
                EditorPage(
                    initialDate: entry.entryDate, editingEntry: entry),
              );
              ref.invalidate(entryByIdProvider(widget.entryId));
              refreshHome(ref);
            },
          ),
          // 删除按钮是最后一个操作：右移 8 后图标字形右缘落在 20 基线上。
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: '删除',
              onPressed: () async {
                final confirmed = await showAppDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('删除这篇日记？'),
                    content: const Text('只删除这一篇，当天其他日记和心情不受影响。'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('取消'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('删除'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await ref.read(diaryRepositoryProvider).deleteEntry(widget.entryId);
                  refreshHome(ref);
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
            ),
          ),
        ],
      ),
      body: entryAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('读取失败：$e')),
        data: (entry) {
          if (entry == null) {
            return const Center(child: Text('这篇日记不存在或已被删除'));
          }
          return ListView(
            controller: _glass.controller,
            padding: AppTheme.pagePadding(context),
            children: [
              // 正文整体一张纯色卡片，内边距与全 App 卡片基线一致（16）。
              PlainCard(
                padding: const EdgeInsets.all(AppTheme.paddingCard),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DateUtils2.formatFull(entry.entryDate),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      entry.title.isEmpty ? '（无标题）' : entry.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(entry.content,
                        style: Theme.of(context).textTheme.bodyLarge),
                    if (entry.imagePaths.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      for (final path in entry.imagePaths)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: GestureDetector(
                            onTap: () {
                              showAppDialog(
                                context: context,
                                builder: (_) => Dialog(
                                  backgroundColor: Colors.transparent,
                                  elevation: 0,
                                  insetPadding: const EdgeInsets.all(20),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(20),
                                    child: Image.file(
                                      File(path),
                                      errorBuilder: (_, __, ___) =>
                                          Container(
                                        height: 200,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerHighest,
                                        alignment: Alignment.center,
                                        child: const Icon(Icons.broken_image,
                                            size: 40),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.file(
                                File(path),
                                errorBuilder: (_, __, ___) => Container(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  alignment: Alignment.center,
                                  child: const Icon(Icons.broken_image),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (entry.tags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      // 标签样式与日记卡片同款（12 号字、无内边距、紧凑触摸区），
                      // 之前是默认 Chip（14 号字 + 默认内边距），比卡片里的大一圈。
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: entry.tags
                            .map((t) => Chip(
                                  label: Text(t,
                                      style:
                                          const TextStyle(fontSize: 12)),
                                  padding: EdgeInsets.zero,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ))
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      '创建于 ${_formatDateTime(entry.createdAt)}　更新于 ${_formatDateTime(entry.updatedAt)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
