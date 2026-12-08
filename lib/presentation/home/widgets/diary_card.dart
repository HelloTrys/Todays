import 'dart:io';

import 'package:flutter/material.dart';
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/presentation/detail/detail_page.dart';
import 'package:todays/presentation/editor/editor_page.dart';

/// 日记卡片：标题、正文摘要、创建时间、心情标签、自定义标签、图片缩略图。
class DiaryCard extends StatelessWidget {
  const DiaryCard({super.key, required this.entry});

  final DiaryEntry entry;

  @override
  Widget build(BuildContext context) {
    final time =
        '${entry.createdAt.hour.toString().padLeft(2, '0')}:${entry.createdAt.minute.toString().padLeft(2, '0')}';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => DetailPage(entryId: entry.id)),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.title.isEmpty ? '（无标题）' : entry.title,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(time, style: Theme.of(context).textTheme.bodySmall),
                  // 图标按钮字形左右各内缩 12，右移 12 后字形右缘落在
                  // 卡片内边距（16）基线上，与标题左缘对齐。
                  Transform.translate(
                    offset: const Offset(12, 0),
                    child: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz, size: 20),
                      onSelected: (value) async {
                        if (value == 'edit') {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => EditorPage(
                                  initialDate: entry.entryDate,
                                  editingEntry: entry),
                            ),
                          );
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'edit', child: Text('编辑')),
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
                  children: entry.tags
                      .map((t) => Chip(
                            label:
                                Text(t, style: const TextStyle(fontSize: 12)),
                            padding: EdgeInsets.zero,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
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
        ),
      ),
    );
  }
}
