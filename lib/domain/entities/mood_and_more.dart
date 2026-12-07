/// 每日主要心情实体。
///
/// 业务规则（需求文档 §六，不可违反）：
/// - 每天只能存在一个主要心情（daily_moods.date 唯一）；
/// - 日记与每日心情独立存储；
/// - 新增日记时，当天已有心情不得自动覆盖；
/// - 删除日记（即使删光当天全部日记）也不删除心情记录。
class DailyMood {
  const DailyMood({
    required this.id,
    required this.date,
    required this.moodTypeId,
    this.note,
    required this.updatedAt,
  });

  final int id;

  /// 心情所属日期（只保留年月日）。
  final DateTime date;

  /// 心情类型 id，对应 mood_types.id（预设或自定义）。
  final String moodTypeId;
  final String? note;
  final DateTime updatedAt;
}

/// 心情类型实体（预设 8 种 + 用户自定义）。
class MoodType {
  const MoodType({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.iconName,
    required this.isCustom,
  });

  final String id;
  final String name;

  /// 颜色 ARGB int 值（与 Moods 预设保持一致）。
  final int colorValue;
  final String iconName;
  final bool isCustom;
}

/// 标签实体。
class Tag {
  const Tag({required this.id, required this.name, required this.createdAt});
  final int id;
  final String name;
  final DateTime createdAt;
}

/// 日记图片实体（图片文件存应用私有目录，此处只存相对路径）。
class DiaryImage {
  const DiaryImage({
    required this.id,
    required this.entryId,
    required this.path,
    required this.createdAt,
  });
  final int id;
  final int entryId;
  final String path;
  final DateTime createdAt;
}

/// 时光胶囊实体：写给未来自己的信，到达开启日期才能查看。
class TimeCapsule {
  const TimeCapsule({
    required this.id,
    required this.title,
    required this.content,
    required this.openDate,
    required this.createdAt,
    required this.isOpened,
  });
  final int id;
  final String title;
  final String content;
  final DateTime openDate;
  final DateTime createdAt;
  final bool isOpened;

  /// 是否已到开启日期。
  bool get canOpen => !DateTime.now().isBefore(openDate);
}

/// 插件注册信息实体。
class PluginInfo {
  const PluginInfo({
    required this.id,
    required this.name,
    required this.version,
    required this.author,
    required this.description,
    required this.entryPath,
    required this.enabled,
    required this.installedAt,
  });
  final String id;
  final String name;
  final String version;
  final String author;
  final String description;
  final String entryPath;
  final bool enabled;
  final DateTime installedAt;
}
