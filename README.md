# Todays

个人日记 + 心情日历 App（Flutter）。

用日历记录时间，用颜色记录心情，用文字记录生活。

## 产品定位

- 轻松、优雅、有陪伴感的个人生活记录工具，不是任务管理软件。
- 首页上方是心情日历，下方是当日日记；每天可写多篇日记，每天只有一个主要心情。
- 数据默认只保存在本地，核心功能完全离线可用。
- 支持 JavaScript 插件扩展（沙箱隔离，插件不能直接访问数据库）。

## 技术栈

- Flutter 3.24.5 + Dart 3.5
- SQLite + Drift（本地数据库）
- Riverpod（状态管理）
- flutter_local_notifications（每日提醒）
- image_picker（图片附件）
- local_auth（生物识别解锁）
- JS 插件运行时：Runtime Adapter 隔离层 + 受控 Host API

## 目录结构

```
lib/
├── main.dart
├── app.dart
├── core/           # 主题、常量、工具
├── domain/         # 实体与仓储接口
├── data/           # Drift 数据库与仓储实现
├── application/    # Riverpod providers
├── presentation/   # 首页 / 编辑器 / 详情 / 统计 / 搜索 / 设置 / 时光胶囊
├── plugins/        # JS 插件系统（runtime / api / manager / 示例插件）
└── shared/         # 公共组件
```

详细开发计划见 [PLAN.md](PLAN.md)。插件 API 文档见 `docs/PLUGIN_API.md`（第五阶段交付）。

## 开发状态

> 以 `PLAN.md` §7 进度日志为准。未实现的功能明确标注「未实现」，不冒充已完成。

当前阶段：第一至第五阶段代码完成且已验证（`flutter analyze` 零问题，`flutter test` 13/13 通过）；第六阶段 APK 构建阻塞——Java 进程 TCP 被沙箱 other_tcp 权限拦截，需用户在 Muse 设置 → Permissions → Direct network protocols 把 other_tcp 改为 Ask/允许后重新构建（见 PLAN.md §6）。

## 构建

```bash
export PATH="$HOME/workspace/flutter/bin:$PATH"
export JAVA_HOME="$HOME/workspace/jdk17"
export ANDROID_HOME="$HOME/workspace/android-sdk"
flutter pub get
flutter analyze
flutter test
flutter build apk --release   # Android APK
```

## 备份与隐私

- 所有日记、心情、图片默认只存本地。
- 支持 JSON / Markdown 导出与完整备份恢复（第四阶段）。
- 支持应用密码锁与生物识别解锁（第四阶段）。

## 支持作者 / 爱发电

Todays 是作者独立开发的个人日记 App。如果它对你有帮助，欢迎通过爱发电支持作者：

作者爱发电主页：https://afdian.com/a/Cr4sh

Todays 订阅激活码在爱发电购买：

- 月付：6 元 / 31 天
- 年付：一次付 60 元 / 365 天（折合每月 5 元）

购买后拿到激活码，在 App 的订阅页点「输入激活码」填入即可开通全部功能；到期后手动续费购买新激活码，不会自动扣款。卸载重装或换手机后，也可以用原来的激活码在订阅页恢复。
