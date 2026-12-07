/// 日记实体（domain 层，纯 Dart，不依赖 Flutter/Drift）。
class DiaryEntry {
  const DiaryEntry({
    required this.id,
    required this.title,
    required this.content,
    required this.entryDate,
    required this.createdAt,
    required this.updatedAt,
    this.tags = const [],
    this.imagePaths = const [],
  });

  final int id;
  final String title;
  final String content;

  /// 记录日期（可补录历史日记，不一定等于 createdAt 的日期）。
  final DateTime entryDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 标签名列表（由 diary_entry_tags 关联展开）。
  final List<String> tags;

  /// 图片本地文件路径列表（由 diary_images 关联展开）。
  final List<String> imagePaths;

  /// 正文摘要（卡片展示用，最多 2 行约 80 字）。
  String get summary {
    final text = content.replaceAll('\n', ' ').trim();
    if (text.length <= 80) return text;
    return '${text.substring(0, 80)}…';
  }

  DiaryEntry copyWith({
    int? id,
    String? title,
    String? content,
    DateTime? entryDate,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<String>? tags,
    List<String>? imagePaths,
  }) {
    return DiaryEntry(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      entryDate: entryDate ?? this.entryDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      tags: tags ?? this.tags,
      imagePaths: imagePaths ?? this.imagePaths,
    );
  }
}
