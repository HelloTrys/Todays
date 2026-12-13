import 'dart:io';

import 'package:flutter/material.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/detail/detail_page.dart';
import 'package:todays/presentation/editor/editor_page.dart';
import 'package:todays/presentation/subscription/paywall_page.dart';

/// 日记卡片：标题、正文摘要、创建时间、心情标签、自定义标签、图片缩略图。
class DiaryCard extends StatelessWidget {
  const DiaryCard({super.key, required this.entry});

  final DiaryEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final time =
        '${entry.createdAt.hour.toString().padLeft(2, '0')}:${entry.createdAt.minute.toString().padLeft(2, '0')}';
    // 滚动列表里的卡片：不透明纯色面 + 细边框 + 极淡阴影，无 BackdropFilter，保证滚动流畅。
    return PlainCard(
      padding: const EdgeInsets.all(AppTheme.paddingCard),
      onTap: () {
        pushPage(context, DetailPage(entryId: entry.id));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.title.isEmpty ? s.untitled : entry.title,
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(time, style: Theme.of(context).textTheme.bodySmall),
              // 图标按钮字形左右各内缩 14，右移 14 后字形右缘正好落在
              // 卡片内边距（16）基线上，与标题左缘对齐。之前右移 12，
              // 字形右缘还在基线内侧 2px。
              Transform.translate(
                offset: const Offset(14, 0),
                child: PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz, size: 20),
                  onSelected: (value) async {
                    if (value == 'edit') {
                      // 只读模式：编辑锁定，弹付费墙。
                      if (!await guardWrite(context)) return;
                      if (!context.mounted) return;
                      await pushPage(
                        context,
                        EditorPage(
                            initialDate: entry.entryDate, editingEntry: entry),
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(value: 'edit', child: Text(s.edit)),
                  ],
                ),
              ),
            ],
          ),
          if (entry.summary.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              entry.summary,
              style: Theme.of(context).textTheme.bodyMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (entry.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: entry.tags
                  .map((t) => Chip(
                        label: Text(t, style: const TextStyle(fontSize: 12)),
                        padding: EdgeInsets.zero,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ))
                  .toList(),
            ),
          ],
          if (entry.imagePaths.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 72,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: entry.imagePaths.length,
                itemBuilder: (context, index) {
                  final path = entry.imagePaths[index];
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(path),
                        width: 72,
                        height: 72,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox(
                          width: 72,
                          height: 72,
                          child: Icon(Icons.broken_image),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
