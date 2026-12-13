/// 插件权限（最小权限原则，默认全部禁止）。
///
/// 权限在安装时向用户展示申请，用户可随时撤销；
/// 危险操作（删除日记）需要二次确认（由 Host API 在调用方处理）。
enum PluginPermission {
  /// 读取授权范围内的日记。
  diaryRead('diary.read', '读取日记', '允许插件读取你的日记内容'),

  /// 创建日记（经宿主业务层写入）。
  diaryCreate('diary.create', '创建日记', '允许插件为你创建日记'),

  /// 修改日记（经宿主业务层写入）。
  diaryUpdate('diary.update', '修改日记', '允许插件修改你的日记'),

  /// 请求删除日记（需用户二次确认）。
  diaryDelete('diary.delete', '删除日记', '允许插件请求删除日记，每次删除都需你确认'),

  /// 读取每日心情。
  moodRead('mood.read', '读取心情', '允许插件读取你的心情记录'),

  /// 请求修改心情。
  moodWrite('mood.write', '修改心情', '允许插件修改你的每日心情'),

  /// 注册首页小组件 / 工具入口。
  uiWidgets('ui.widgets', '界面扩展', '允许插件在首页注册小组件与工具入口'),

  /// 创建本地提醒。
  notifications('notifications', '本地提醒', '允许插件为你创建本地提醒'),

  /// 插件专属键值存储（仅自己的空间）。
  storage('storage', '插件存储', '允许插件保存自己的数据，与其他插件隔离'),

  /// 联网请求（默认关；仅 https，域名需用户逐个确认）。
  network('network', '联网', '允许插件通过 https 访问你确认过的域名');

  const PluginPermission(this.id, this.name, this.description);

  final String id;
  final String name;
  final String description;

  static PluginPermission? byId(String id) {
    for (final p in PluginPermission.values) {
      if (p.id == id) return p;
    }
    return null;
  }
}
