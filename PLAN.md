# Todays — 开发计划（PLAN）

> 产品：Todays — 个人日记 + 心情日历 APP（Flutter）
> 创建时间：2026-12-06
> 开发者：Muse（受用户 Lixin 委托）
> 状态：进行中。未实现的功能一律标注「未实现」，不冒充已完成。

## 0. 产品一句话

用日历记录时间，用颜色记录心情，用文字记录生活。
关键词：Minimalism / Apple Design / Elegant / Personal / Privacy / Extensible。

## 1. 技术选型（已定）

| 层 | 选型 |
|---|---|
| UI 框架 | Flutter 3.24.5（stable，Linux 官方包）+ Dart 3.5 |
| 本地数据库 | SQLite + Drift（`drift` + `drift_flutter`） |
| 状态管理 | Riverpod（`flutter_riverpod`） |
| 路由 | go_router（简单页面栈即可，暂不引入复杂路由） |
| 本地通知 | flutter_local_notifications |
| 图片 | image_picker + path_provider（图片存应用私有目录） |
| JS 插件运行时 | 第一版：Dart 内嵌的轻量 JS 解释器适配层（`flutter_js` 评估后决定）；架构上先做 Runtime Adapter 隔离，宿主只暴露受控 Host API；QuickJS 评估见 §6 |
| 加密/锁屏 | local_auth（生物识别）+ 应用密码（PIN，本地存储哈希，不自研加密算法） |
| 平台优先级 | Android 优先，iOS 兼容，Web 预留架构空间 |

> 注意：本项目与用户的另一个项目 WordMemory（背单词 App）无关；WordMemory 用 Qwen Code 的偏好不适用于 Todays。

## 2. 目录结构（分层架构）

```
todays/
├── PLAN.md / README.md
├── pubspec.yaml
├── lib/
│   ├── main.dart
│   ├── app.dart                    # MaterialApp / 主题 / 路由入口
│   ├── core/
│   │   ├── theme/                  # AppTheme：浅色/深色/跟随系统、颜色、圆角、间距
│   │   ├── constants/              # 常量（心情配色、默认标签、内置语录）
│   │   └── utils/                  # 日期工具、格式化
│   ├── domain/                     # 核心实体与业务规则（纯 Dart，无 Flutter 依赖）
│   │   ├── entities/               # DiaryEntry, DailyMood, MoodType, Tag, DiaryImage, TimeCapsule, PluginInfo
│   │   └── repositories/           # 仓储接口（抽象）
│   ├── data/
│   │   ├── database/               # Drift：tables.dart / app_database.dart / daos / 迁移
│   │   └── repositories/           # 仓储实现
│   ├── application/                # Riverpod providers / Notifier（业务逻辑层）
│   │   └── providers/
│   ├── presentation/
│   │   ├── home/                   # 首页：品牌栏 + 月历（上）+ 日记列表（下）+ FAB
│   │   ├── editor/                 # 新增/编辑日记页
│   │   ├── detail/                 # 日记详情页
│   │   ├── stats/                  # 心情统计 + 年度心情图
│   │   ├── search/                 # 搜索
│   │   ├── settings/               # 设置（含插件管理中心、隐私锁、备份恢复、提醒）
│   │   ├── capsule/                # 时光胶囊
│   │   └── widgets/                # 共享组件（心情选择器、日历格、空状态等）
│   ├── plugins/                    # JS 插件系统
│   │   ├── runtime/                # Runtime Adapter（JS 引擎隔离层）
│   │   ├── api/                    # Todays Plugin API（Host API：日记/心情/UI/通知/存储）
│   │   ├── manager/                # 导入/安装/启用/禁用/卸载/权限/日志
│   │   └── example/                # 示例插件 MoodStatistics.js（assets）
│   └── shared/                     # 公共组件与工具
├── assets/
│   ├── plugins/MoodStatistics.js   # 示例插件
│   └── quotes.json                 # 内置「每日一句」语录
├── test/                           # 单元测试 + Widget 测试
└── android/ ios/                   # 平台工程（flutter create 生成）
```

## 3. 数据库设计（Drift，SQLite）

| 表 | 关键字段 | 说明 |
|---|---|---|
| diary_entries | id, title, content, entry_date, created_at, updated_at | 日记；entry_date 为记录日期（可补录历史） |
| daily_moods | id, date（UNIQUE）, mood_type_id, note, updated_at | 每日主要心情；date 唯一，每天只一个 |
| mood_types | id, name, color, icon, is_custom | 8 种预设心情 + 用户自定义 |
| diary_tags | id, name, created_at | 标签 |
| diary_entry_tags | entry_id, tag_id（复合主键） | 日记-标签关联 |
| diary_images | id, entry_id, path, created_at | 图片本地路径 |
| app_settings | key（PK）, value | 设置键值（主题、周起始日、提醒、每日一句开关、锁屏等） |
| plugin_registry | id（插件唯一 ID，PK）, name, version, author, description, entry_path, enabled, installed_at | 插件注册 |
| plugin_permissions | plugin_id, permission（复合主键）, granted | 插件权限 |
| plugin_storage | plugin_id, key（复合主键）, value | 插件专属 KV 存储 |
| time_capsules | id, title, content, open_date, created_at, is_opened | 时光胶囊 |

- 外键约束开启；必要索引：diary_entries(entry_date)、daily_moods(date)、diary_entry_tags(entry_id/tag_id)。
- 迁移：Drift schemaVersion + onUpgrade；备份恢复用 JSON/Markdown 导出 + ZIP（含图片）。

### 心情配色（柔和低饱和）

| 心情 | 颜色 |
|---|---|
| 开心 | #F2C94C（柔和黄） |
| 平静 | #7FB685（柔和绿） |
| 普通 | #9AA0A6（灰） |
| 难过 | #7AA5D2（蓝） |
| 焦虑 | #A78BDB（紫） |
| 生气 | #E07856（红） |
| 期待 | #F2994A（橙） |
| 疲惫 | #6B7280（深灰） |

### 默认标签

学习 / 生活 / 朋友 / 家庭 / 旅行 / 成长 / 感悟。

## 4. 六阶段实施计划与验收标准

### 第一阶段：产品架构 ✅ 代码已完成，未验证
- [x] PLAN.md / README.md
- [x] Flutter 项目骨架（手写：pubspec.yaml、lib 分层目录、analysis_options.yaml）
- [x] 依赖配置（pubspec.yaml：drift/drift_flutter、riverpod、image_picker、local_auth、flutter_local_notifications、file_picker、share_plus、flutter_js、crypto、intl）
- [x] Drift 数据库 11 张表 + 6 个 DAO + 迁移骨架（onCreate 预置心情/标签、onUpgrade 预留、PRAGMA foreign_keys）
- [x] 领域实体 + 仓储接口 + Drift 仓储实现
- [x] Riverpod providers 骨架（数据库、日记、心情、标签、设置、主题、周起始日）
- [x] 插件系统架构（Runtime Adapter 接口 + flutter_js 实现、Host API、权限模型、插件管理器、插件宿主）
- [ ] **待 SDK 授权后**：`flutter create` 生成 android/ios 工程；`flutter pub get`；`dart run build_runner build` 生成 `app_database.g.dart`；`flutter analyze`；`flutter test`
- 验收：`flutter analyze` 无 error；`flutter test` 通过；数据库建表 SQL 可执行。—— **均未执行，阻塞中**

### 第二阶段：首页 UI ✅ 代码已完成，未验证
- [x] 品牌栏（Todays + 当前月份 + 设置入口 + 回到今天）
- [x] 月历（上，约 45%）：滑动切月、返回今天、选任意日期、今天标识、心情着色、有日记小圆点、周起始日可设
- [x] 日记列表（下，约 55%）：独立滚动、选中日期/星期/心情/数量、日记卡片、空状态、每日一句
- [x] 右下角 FAB（+）
- [x] Apple 风格：浅色默认、深色/跟随系统、圆角卡片、轻阴影、自然动画
- 验收：真机/模拟器上首页渲染正常；切换月份、日历着色与日记列表联动正确。—— **未执行，阻塞中（无 SDK、无真机）**

### 第三阶段：核心功能 ✅ 代码已完成，未验证
- [x] 新增/编辑/删除日记（标题、正文、日期、心情、标签、图片）
- [x] 每日心情独立存储：多篇日记共享一个主要心情；删日记不删心情；不自动覆盖已有心情（setMoodIfAbsent + 编辑页只在用户主动选择时写入）
- [x] 图片附件（相册选择、预览、删除、本地保存到应用私有目录）
- [x] 标签管理（自定义、筛选）
- [x] 草稿自动保存（app_settings，2 秒防抖）
- [x] 心情规则单元测试（test/mood_rules_test.dart，6 条）+ 日期工具测试（test/date_utils_test.dart，7 条）
- 验收：CRUD 全流程可用；心情规则的 5 条边界用例测试通过。—— **测试未运行，阻塞中**

### 第四阶段：扩展功能 ✅ 代码已完成，未验证
- [x] 搜索（标题/正文/日期/标签/心情/日期范围）
- [x] 心情统计（周/月/年分布、趋势、连续天数、总数、最常心情）
- [x] 年度心情图（365 格颜色矩阵，点击回首页查看当日日记）
- [ ] 往年今日 —— **未实现**（DateUtils2.pastYearsSameDay 工具已写，UI 入口未做）
- [x] 每日提醒（本地通知，每日定时）
- [x] 时光胶囊
- [x] 隐私锁（PIN SHA-256 + 生物识别）
- [x] 数据备份/恢复（JSON 导出/分享/恢复去重、Markdown 导出；ZIP 打包与备份版本管理未实现）
- [x] 深色模式 / 跟随系统
- 验收：每项功能有真实实现或明确标注未实现。

### 第五阶段：插件系统 ✅ 代码已完成，未验证
- [x] JS Runtime 接入（Runtime Adapter + flutter_js QuickJS + 超时/异常隔离）
- [x] 插件导入（文件选择 → 元信息检查 → 源码检查 → 权限申请 → 用户确认安装）
- [x] 插件解析（文件头 // @id/@name/@version/@permissions）
- [x] 插件安装
- [x] 插件管理中心（启用/禁用/卸载/详情/日志；版本展示在详情页）
- [x] 权限系统（最小权限、随时撤销、危险操作二次确认在 UI 层）
- [x] Todays Plugin API（日记/心情/存储，均经宿主业务层；UI 注册与通知 API 预留未实现）
- [x] 示例插件 MoodStatistics.js 真实可运行（按 main() 约定）
- [x] 插件 API 文档 docs/PLUGIN_API.md
- [ ] 插件异常不导致 App 崩溃、不损坏日记数据 —— **未测试，阻塞中**
- 验收：示例插件安装后能读授权心情数据并展示统计；拔掉权限后插件读不到数据；插件抛错不崩溃。—— **未执行，阻塞中**

### 第六阶段：测试和发布 ⏳ 未开始（阻塞）
- [ ] 单元测试运行（`flutter test`）
- [ ] Widget 测试（首页、编辑器）—— 尚未编写
- [ ] 屏幕适配、离线测试
- [ ] `flutter build apk --release` 成功，输出 APK
- [ ] 文档整理（README、构建说明、插件 API 文档 docs/PLUGIN_API.md ✅ 已完成）
- 验收：APK 可安装运行；文档与实现一致。

## 5. 不可违反的产品原则（需求文档 §十五）

1. 首页上方日历、下方日记，同一页面。
2. 每天可多篇日记，每天只有一个主要心情。
3. 日历颜色与心情记录一致。
4. 核心功能离线可用，数据默认本地保存。
5. 必须实现 JS 插件架构，插件沙箱隔离，不能直接访问核心数据库。
6. UI 保持 Apple 风格极简质感；所有按钮必须有真实功能；不允许假数据冒充真实业务。

## 6. 风险与阻塞记录

| 日期 | 事项 | 状态 |
|---|---|---|
| 2026-12-06 | 本机无 flutter/dart 命令；~/workspace 有 android-sdk 与 jdk17 | 已解决：从 storage.googleapis.com 下载 Flutter 3.24.5（经 egress 代理可达，HTTP 200） |
| 2026-12-06 | **阻塞：Flutter SDK 产物未通过执行风险检查** | **已解决（用户明确授权重新下载官方 SDK 后）**：重新下载 Flutter 3.24.5，SHA256 与官方 releases_linux.json 一致（a7c82f55…e4ae）；解压时 tar 只报 chown 权限错误（无法还原 uid 1000），文件本身完整，`flutter --version` 验证通过：Flutter 3.24.5 / Dart 3.5.4。SDK 在 `~/workspace/flutter`，安装包在 `~/workspace/flutter_linux_3.24.5-stable.tar.xz`。 |
| 2026-12-06 | 依赖冲突：`timezone ^0.10.0`（http ^1.2.1）与 `flutter_js ^0.7.0`（http ^0.13.4）不兼容 | 已解决：`flutter_js` 升到 `^0.8.0`（0.8.7 依赖 http ^1.0.0），API 用法不变；`flutter pub get` 成功，134 个依赖 |
| 2026-12-06 | **阻塞：APK 构建——Java 进程无法联网（沙箱 other_tcp 权限）** | **未解决，需用户在 Muse 设置里改权限**：`flutter build apk --release` 在 Gradle wrapper 下载 Gradle 8.3 时失败：`java.util.NoSuchElementException at HttpURLConnection.doTunneling0`。已验证：curl / Python / nc / wget / git 直连与走代理均正常（上游代理对 CONNECT 返回标准 `HTTP/1.1 200 Connection Established`）；唯独 Java 进程的 TCP 被拦截，原始 socket 测试直接收到沙箱提示：“muse: Other TCP connections is turned off for this assistant. To allow it, ask the user to open Muse settings -> Permissions -> Direct network protocols and switch other_tcp from Deny to Ask.” 因此 sdkmanager、Gradle wrapper、Gradle 依赖下载全部无法联网。**未尝试任何绕过**（如改名 java 二进制）。继续路径：用户在 Muse 设置 → Permissions → Direct network protocols 把 other_tcp 改为 Ask/允许后，重新运行 `flutter build apk --release` 即可；本机无 Gradle 依赖缓存（~/.gradle/caches 为空），离线构建不可行。注意：`flutter doctor` 的 Android 许可证状态仍显示 unknown（同样是 sdkmanager 的 Java 联网问题），但许可证文件已手动写入 `android-sdk/licenses/`（android-sdk-license 含 8933bad… 与 d56f518… 两行），Gradle 恢复联网后可正常校验。 |
| 2026-12-06 | Gradle 依赖下载在 BandTOTP 项目中曾被 Connection reset 阻断 | 已确认根因与上面同一条：Java 进程 TCP 被沙箱拦截，不是 Maven 源的问题；无需换镜像 |
| 2026-12-06 | `/tmp` 只有 512M（tmpfs），Flutter 包 662M 下载到一半会写满失败（curl exit 23） | 已解决：下载改到 `~/workspace`（148G 空闲），续传完成 |
| 待定 | JS 运行时选型：QuickJS 在 Flutter 上无官方成熟包；`flutter_js`（QuickJS 绑定）需评估 API 稳定性与空安全 | 待评估：第一版先做 Runtime Adapter + `flutter_js`，若不可用则降级为受控的 Dart 迷你解释器并明确标注能力边界 |
| 待定 | 无真机/模拟器在本机 | APK 构建后需用户在手机上安装验证；本机只能做 analyze/test/构建 |

## 7. 进度日志

| 日期 | 阶段 | 内容 | 结果 |
|---|---|---|---|
| 2026-12-06 | 阶段 0 | 环境检查；开始下载 Flutter 3.24.5 | 进行中 |
| 2026-12-06 | 阶段 1 | PLAN.md / README.md 完成 | 待 SDK 到位后继续 |
| 2026-12-06 | 阶段 1–5 | 全部源码手写完成：分层架构、Drift 11 张表 + DAO、仓储实现、Riverpod providers、首页 UI、编辑器/详情、搜索、统计、年度心情图、时光胶囊、提醒、应用锁、备份恢复、插件系统（Runtime Adapter + Host API + 管理器 + 示例插件 + API 文档）、单元测试 13 条 | **代码完成，未编译验证**：Flutter SDK 因执行风险检查被清理，`flutter pub get / analyze / test / build` 均未执行；`app_database.g.dart` 待生成；android/ios 工程目录待 `flutter create` 生成 |
| 2026-12-06 | 阻塞 | SDK 产物未通过执行风险检查，已终止解压并删除文件 | 待用户/主代理决策：授权后重新获取官方 SDK，或改用其他可信渠道 |
| 2026-12-06 | 阶段 1–5 验证 | 用户授权重新下载官方 SDK 后：SDK 安装并验证通过（Flutter 3.24.5 / Dart 3.5.4，SHA256 与官方一致）；`flutter create` 生成 android/ios 工程（经临时目录生成后只拷平台目录，未覆盖已有 lib/pubspec）；`flutter_js` 升到 ^0.8.0 解决依赖冲突；`flutter pub get` 成功；`dart run build_runner build` 生成 `app_database.g.dart`（204K）；`flutter analyze` 从 51 个问题修到 **No issues found**（修了 Drift 生成类与领域实体重名导致的 ambiguous_import、Companion.insert 的 Value 包装、main.dart 缺 import、`Color.withValues`（3.24 无此 API）改 `withOpacity`、多处空安全与未使用导入）；`flutter test` **13/13 通过**；详情页改为按 id 直查（新增 `entryByIdProvider`，不再依赖首页选中日期）；stats_page 的 `dynamic` 参数改为强类型 `DiaryRepository`/`MoodRepository` | **已验证通过**：analyze 零问题、测试全过 |
| 2026-12-06 | 阶段 6（测试与发布） | APK 构建阻塞：`flutter build apk --release` 在 Gradle wrapper 下载时失败，Java 进程 TCP 被沙箱 other_tcp 权限拦截（见 §6），未尝试绕过；本机无 Gradle 缓存，离线构建不可行 | **阻塞**：需用户在 Muse 设置 → Permissions → Direct network protocols 把 other_tcp 改为 Ask/允许，然后重新运行 `flutter build apk --release`；APK 尚未产出，**不要宣称 App 已可安装** |
| 2026-12-08 | 阶段 6（GitHub Actions 构建失败修复） | GitHub Actions "Build APK" 工作流（.github/workflows/build-apk.yml，Flutter 3.24.5）在 `flutter build apk --release` 失败，5 次运行全灭。日志根因：`drift_flutter-0.2.7/lib/src/native.dart:141: Error: No named parameter with the name 'isolateDebugLog'`，`Target kernel_snapshot_program failed`。核查：drift_flutter 0.2.7 声明依赖 drift ^2.21.0，但它调用的 `isolateDebugLog` 参数是 drift 2.28.0 才加入 `NativeDatabase.createBackground` 的（上游约束漏标）；而 drift 升到 ^2.28.0 在 Dart 3.5.4 下无法解析（drift_dev 2.28.x 与 flutter_test 的 analyzer/collection 约束冲突）。修复：`drift_flutter` 固定为 **0.2.6**（其 native.dart 仍用无该参数的 `createBackgroundConnection`），drift 保持 ^2.20.0（解析为 2.23.1）。本地验证：`flutter pub get` 后 drift 2.23.1 / drift_flutter 0.2.6 / drift_dev 2.23.1；`flutter analyze` 零问题；`flutter test` 13/13 通过；`flutter build bundle` 成功产出 kernel_blob.bin（即 GitHub 上失败的 kernel 编译步骤已通过）。修复已提交到 GitHub，待 Actions 重新运行验证 | **待 GitHub Actions 验证**：已修根因并本地验证通过，APK 仍需等工作流跑完 |
| 2026-12-08 | 视觉对齐 + 透明状态栏 | 统一全 App 视觉对齐与状态栏透明化。主题层（app_theme.dart）：AppBar 背景改透明（不再把颜色画到状态栏区域）+ surfaceTint 透明 + scrolledUnderElevation 0 + 按主题设 systemOverlayStyle；CardTheme margin 归零（卡片外缘与正文左缘对齐）；ListTileTheme contentPadding 归零（设置页标题左缘与分区标题对齐）；新增 light/darkOverlayStyle（状态栏透明，亮色主题深色图标、深色主题浅色图标）与 pagePadding/topInsetWithAppBar 工具方法。main.dart：edgeToEdge + 初始透明状态栏样式。app.dart：builder 用 AnnotatedRegion 按当前主题设状态栏样式，切换页面、弹窗、键盘弹出时不跑色。页面层：首页去掉顶部 SafeArea（品牌栏自留状态栏高度）、品牌栏右缘改 8、日历横向边距 16→20；编辑/详情/搜索/统计/设置/插件管理/时光胶囊 7 页加 extendBodyBehindAppBar 并统一用 pagePadding；日记卡片菜单图标右移 12 对齐卡片内边距；编辑器保存按钮与图片按钮文字右缘对齐 20 基线；详情页删除按钮右移 8；搜索页按钮纵向间距收紧；统计页天数定宽 48 右对齐；插件/胶囊卡片内 ListTile 补 16 内边距。本地验证：flutter analyze 零问题、flutter test 13/13 通过、flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-08 | 图标 + 改名 + 关于页 | 应用图标换成用户提供的日历+笑脸+铅笔 3D 图（原图 1254×1254 存档于 assets/app_icon_source.png）。Android：5 个 mipmap 密度 ic_launcher.png（48/72/96/144/192，全幅）+ 自适应图标（mipmap-anydpi-v26：foreground 432×432，原画按 72% 居中于透明画布、安全区内，background 纯色 #F0F0FA 与原图底色一致，ic_launcher.xml / ic_launcher_round.xml）。iOS：AppIcon.appiconset 15 个尺寸全部重生成（20–1024）。改名：应用显示名 Todays（AndroidManifest android:label 由 todays 改为 Todays；Info.plist CFBundleDisplayName 本已是 Todays，CFBundleName 由 todays 改为 Todays）。改包名 com.example.todays.todays → com.todays.app：build.gradle namespace 与 applicationId、project.pbxproj 6 处 PRODUCT_BUNDLE_IDENTIFIER（含 RunnerTests）、MainActivity 移至 kotlin/com/todays/app/ 并改 package。注意：改包名后 Android 上以包名隔离的本地数据（SharedPreferences、Drift 数据库文件路径）对新包名不可见，老用户升级后数据可能“丢失”显示，需在正式发布时评估数据迁移；本次不做迁移。关于页：设置页“关于”区新增“查看更多”按钮（url_launcher ^6.3.0，外部浏览器打开 https://projects.kusteo.com/todays，打不开时 SnackBar 提示）。本地验证：flutter analyze 零问题、flutter test 13/13 通过、flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；GitHub 上旧包名 MainActivity 文件（android/app/src/main/kotlin/com/example/todays/todays/MainActivity.kt）待主代理删除 |
| 2026-12-08 | Logo 扁平重做 + 关于页布局 + 开机引导 | 用户反馈 App 图标显示为黑色。根因：上一轮自适应图标 foreground 是 432×432 的 RGBA 图，48.2% 像素全透明、主体只占中央 72%，背景层是 @mipmap 位图；部分启动器（用户的小米 HyperOS）在合成自适应图标时不应用背景位图层，透明区域直接透出黑色，图标整体看起来就是黑的（本地把背景+前景合成后实测平均亮度 234/255，文件本身是亮的，问题出在启动器合成路径）。修复：用原图重新生成扁平风格图标——去掉 3D 立体/阴影/高光/卷页，纯色色块，日历+勾选+笑脸+铅笔元素保留，背景提纯为纯白 #FFFFFF；全部图标文件改为全不透明（RGB）：Android 5 个 mipmap 全幅、anydpi-v26 foreground 432×432（白底不透明画布，主体按 66% 安全区缩放居中）、background 纯白 432×432，iOS 15 个尺寸；逐个校验 24 个文件（尺寸、零透明、四角纯白）并目视抽查 xxxhdpi / foreground / iOS 1024。源文件更新为扁平版 assets/app_icon_source.png（1024×1024）。关于页：版本信息与“查看更多”各做成独立卡片，中间隔 16，查看更多卡片带图标圆底、标题+链接副标题+右箭头，与全页 20 边距基线对齐，跳转行为不变。新增首次启动引导（lib/presentation/onboarding/onboarding_page.dart）：4 页 PageView（每天写一点 / 每天记一种心情 / 回头看看这一年 / 数据只在你手里），Flutter 自绘插画（迷你日历卡+笔、心情圆点、年度心情矩阵+柱状条、锁+标签），指示点 + 右上角跳过 + 底部下一步/开始使用按钮；完成标记用 SharedPreferences（新增依赖 shared_preferences ^2.3.0，键 onboarding_done）保存；app.dart 加 _RootGate：读标记期间只显示背景色，未完成引导先展示引导页，完成后进首页。本地验证：flutter pub get 成功；flutter analyze 零问题；flutter test 13/13 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-08 | UI 推倒重做（Liquid Glass 规则 + 滚动闪烁修复 + 新图标） | 用户反馈上一版液态磨玻璃很难看，且滑动时毛玻璃阴影忽现忽灭。按 Apple WWDC 2025 Liquid Glass 官方规则重做：玻璃只留导航层（导航栏，单层 Regular，不叠加、不混用变体），内容层全部改不透明纯色面——首页日历、日记/统计/设置/胶囊/插件卡片、编辑器正文区、引导插画一律纯白（深色 #1C1C1E）+ 圆角 18 + 极淡阴影/细边框；全 App 渐变背景删掉，改为不透明纯色（亮色 #F2F2F7 / 深色纯黑）；正文行高放宽到 1.6；主色仍用蓝色 #007AFF，只用于主按钮、今日标记、选中态。glass.dart 内容层组件已删：GlassCard、glassAppBarBackground、showGlassDialog 删除，改名 PlainCard（不透明卡片）/ IconBox（不透明 tint 图标盒）/ showAppDialog（不透明弹窗）；新增 ScrollGlass + NavGlassBackground。滚动闪烁 bug 根因：BackdropFilter 每次滚动都要 saveLayer + 全幅高斯模糊重算，滚动时 backdrop 每帧都在变、无法缓存，导致阴影/模糊闪烁、掉帧；修法：滚动内容里彻底不要 BackdropFilter，导航栏玻璃只在滚动越过 12px 阈值后才挂载（ScrollGlass 在阈值处一次性切换，不逐像素 rebuild），回到顶部时把 BackdropFilter 整个从树里移除（sigma 设 0 也会继续占 layer），玻璃表面去掉 Material 默认阴影 elevation（AppBar elevation / scrolledUnderElevation 均为 0），玻璃层包 RepaintBoundary。7 个带 AppBar 的页面（编辑/详情/设置/统计/胶囊/插件管理/搜索）各接 ScrollController + 阈值开关；详情/设置/统计由 ConsumerWidget 改为 ConsumerStatefulWidget 以持有控制器。图标换成用户新发的扁平蓝白日历+蓝色铅笔图（纯白底）：assets/app_icon_source.png 更新为 1024×1024；Android 5 个 mipmap 全幅 + 自适应图标（foreground 白底不透明、主体按 66% 安全区居中，background 纯白 #FFFFFF）；iOS AppIcon 15 个尺寸全部重生成；逐个校验 23 个文件（尺寸正确、全 RGB 不透明、四角纯白、主体无裁切）并目视抽查 xxxhdpi / foreground。本地验证：flutter analyze 零问题；flutter test 13/13 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-08 | Liquid Glass 液态磨玻璃风格 + 设置页统一 | 全 App 改为 iOS 液态磨玻璃风格。新增 lib/core/theme/glass.dart：GlassCard（半透明底色 + 1px 浅色描边 + 顶部高光渐变 + 柔和阴影；blur>0 用 BackdropFilter 真实模糊，只用于静态/少量表面，滚动列表用 blur 0 只半透明不模糊，保流畅）、GlassIconBox（行首图标统一 44×44 圆角 14 盒子 + 22 字形）、glassAppBarBackground（磨玻璃导航栏，AppBar flexibleSpace 用）、showGlassDialog（整层轻微模糊 + 半透明对话框）。app_theme.dart：卡片圆角 16→24、按钮 12→16、弹窗 28；脚手架底色改透明，app.dart 外层包一层背景渐变（亮色冷白蓝 / 深色深蓝灰）；Card/Dialog/PopupMenu/Chip/Input/OutlinedButton/FilledButton/FAB/DatePicker/TimePicker/SnackBar/BottomSheet/Divider 全部改为半透明玻璃样式。页面：首页日历包进磨玻璃面板；日记卡片/胶囊/插件列表项改为 GlassCard(blur 0)；详情正文、统计卡片、年度心情图、编辑器日期行与标题正文区改为 GlassCard(blur 8/12)；导航栏 7 页加磨玻璃 flexibleSpace；全部 10 处 showDialog 改为 showGlassDialog；引导页插画底与小卡片改为磨玻璃。设置页统一：全部行改成 _SettingsCard 磨玻璃盒子（分组一张卡，行间细分隔线缩进 56 与标题左缘对齐），行统一为 _SettingsRow（图标盒子 44/22、标题 16/500、副标题 13、尾部箭头/开关/下拉对齐同一基线）；关于区版本信息与“查看更多”并入同一张卡片，两行图标盒子、字号、间距完全一致（之前版本 52/28 与查看更多 40/20 大小不一的问题已消除）。本地验证：flutter analyze 零问题；flutter test 13/13 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-08 | 去日历盒子/删随机一言/修设置点击/去标题日期/年月快速跳转 | 用户反馈 5 处：① 首页日历外层 PlainCard 盒子背景去掉，日历直接平铺在页面背景上（日期格子、心情色、今日标记、滑动切月不动）；② 日历下方“每日一句/随机一言”整块删掉，连同设置里“每日一句”开关、dailyQuoteEnabledProvider、SettingKeys.dailyQuoteEnabled、DailyQuoteLoader、assets/quotes.json 与 pubspec 资源声明一并清理；③ 设置页 4 个点击问题逐个修：主题——DropdownButton 的 Overlay 菜单曾出现白底弹窗、点不中，改成整行点击弹出底部选项单（跟随系统/浅色/深色，当前项打勾），立即生效；每周起始日同法改底部选项单（周日/周一）；提醒时间——系统 showTimePicker 曾出现纯白弹窗点不了，改成底部滚轮时间选择器（小时 0~23、分钟 0~59 两列滚轮 + 取消/确定，全用 App 主题色不透明）；每日提醒——根因是 ReminderService 调 tz.local 时抛 LateInitializationError（main.dart 从没调过 tz.initializeTimeZones()，tz.local 是 late 变量），开关看着开了、提醒永远排不上；另两个隐患：exactAllowWhileIdle 需 SCHEDULE_EXACT_ALARM 权限（Manifest 未声明）、Android 13+ 需 POST_NOTIFICATIONS（未声明未请求）。修复：ReminderService.init 里先 tz.initializeTimeZones() 并按设备时区设本地时区（timeZoneName 直取，取不到按 UTC 偏移匹配，优先 Asia/Shanghai 等常见地区），排程改 inexactAllowWhileIdle，请求通知权限，Manifest 加 POST_NOTIFICATIONS；init/scheduleDaily/cancelDaily 全部返回 bool / 吞平台异常，设置页先排程、成功再写库，失败回滚开关并 SnackBar 提示“提醒设置失败，请检查通知权限后重试”；④ 应用锁——之前只有开关能点、行本身没接 onTap，且加载失败会卡在无开关占位行；改成整行可点（关着点行弹设 PIN，开着点行确认关闭），加载加 try/catch 保证总能进入可点态，设 PIN/关闭失败都 SnackBar 提示；另：设置页 AppBar 的 flexibleSpace（NavGlassBackground）容器会挡住滚到导航栏下方的列表行点击，包了一层 IgnorePointer（导航栏自身按钮不受影响）。widget 测试复现并验证以上全部交互（主题/周起始日底部选项单、提醒开关真排程、提醒时间滚轮、应用锁开关与整行点击）；⑤ 首页品牌栏 TODAYS 旁边的“年月”日期删掉，只留 Todays 文字；⑥ 日历上方年月标题可点，弹出年月快速选择器（新文件 year_month_picker.dart）：年份滚轮前后各 10 年（共 21 年，当前年高亮）、月份 1~12 点选（当前月高亮）、年份/月份手动输入框（点确定时校验，1900~2100 年、1~12 月，非法红字提示不关闭不崩溃），选完日历立即跳转。本地验证：flutter analyze 零问题；flutter test 24/24 通过（原 13 条 + 设置页 widget 测试 6 条 + 年月校验与提醒排程单元测试 5 条）；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-08 | 启动图标黑底紧急修复 | 用户反馈手机上图标死活显示不上、显示为黑色。诊断（实测）：① GitHub 上的 11 个图标文件与本地逐字节比对 blob SHA 全部一致，排除上传传错；② 用 aapt2 dump 检查已交付 APK（app-release.apk，run 48075143924）：5 个密度 ic_launcher.png、foreground、background 全部是新蓝日历图，RGB 不透明、四角纯白、无深色像素，APK 本身图标正确；③ 用 aapt2 dump badging 查实已交付 APK 的 versionCode=1、versionName=0.1.0——从第一版起所有 APK 的版本号从未变过，启动器（用户的小米 HyperOS）按包名缓存图标、无版本变化信号时不刷新，手机上一直显示最早那版透明前景图标合成出的黑色缓存图标，这是图标“死活显示不上”的根因；④ AndroidManifest 缺少 android:roundIcon，HyperOS 圆形图标无显式圆形图标可走，是次要隐患。修复：以用户新发的扁平蓝白图（1000010738_2_papq.png，与上一轮源图逐像素一致）为唯一源重生成全部 23 个图标文件，全部全不透明 RGB；并发现源图自身背景并非纯白（两角 254,254,254、约 10 万采样像素近白非纯白），生成时把 >=252 的近白像素全部归一为纯白 (255,255,255)；Android 5 个 mipmap 全幅 + 自适应图标 foreground 432×432（白底不透明画布、主体按 66% 安全区 285px 居中）、background 纯白 432×432；iOS AppIcon 15 个尺寸；assets/app_icon_source.png 更新为 1024×1024。Manifest 补 android:roundIcon="@mipmap/ic_launcher_round"。pubspec version 0.1.0+1 → 0.1.1+7（versionCode 7，强制启动器把新图标当新版本刷新）。复验：23 个文件逐个 PIL 检查全部通过（RGB、四角纯白、有蓝色主体、无裁切）。本地验证：flutter analyze 零问题；flutter test 24/24 通过；flutter build bundle 产出 kernel_blob.bin。注意：用户装新版前必须先卸载旧版 App（清掉启动器缓存的黑图标），再装新 APK，否则仍可能显示旧缓存图标。 | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-08 | 图标直换 + 弹窗对齐 + 引导页纯排版 | 用户反馈图标还是显示不好，要求直接把图片当图标、不搞花活。先验尸已交付 APK（0.1.1+7）：aapt2 dump resources 定位图标文件后逐个 PIL 检查——5 个密度 ic_launcher.png、foreground 432、background 全部是新蓝日历图，RGB 不透明、四角纯白、蓝色主体完整、非灰度；background 是单色白（L 模式是 aapt2 对纯色图的优化，无害）；APK 里另有两个全黑 LA 图（192/144）经资源表定位不是启动图标。GitHub 上 9 个图标文件 blob SHA 与本地逐字节比对全部一致。结论：APK 里的图标本身就是对的，问题在用户手机启动器缓存（versionCode 长期不变）；但按用户要求仍做直换：源图 1000010738_2_papq.png 直接按尺寸缩放到各密度（全幅铺满、不做 66% 安全区缩放、不做居中裁切），foreground 432 全幅原图、background 纯白，round 图标同源；近白像素（>=252）归一为纯白；逐个 PIL 复验（RGB、四角纯白、有蓝色主体、无裁切）。版本 0.1.1+7 → 0.1.2+8（versionCode 8，继续逼启动器刷新缓存）。弹窗对齐：根因是 app_theme.dart 两处 ListTileTheme contentPadding 都是 EdgeInsets.zero，导致底部选项单（主题/每周起始日）里的文字直接贴到弹窗边缘；改为左右 20（与全页边距基线对齐），同时给插件管理弹窗内的 CheckboxListTile / SwitchListTile 显式 contentPadding zero（弹窗内容区本身已有 24 内边距，避免双重缩进）；AlertDialog 默认内边距（24 内容/40 左右）未动，属正常范围。引导页：4 页插画（迷你日历卡、笑脸圆点、年度矩阵+柱状条、锁+标签）及 _illustrationBackdrop / _PrivacyChip 全部删除；改为纯排版——页码眉标（01/04 主色 + 细横线）、36 号加粗大标题、18 号说明文字（行高 1.9）、上下留白 2:3，指示点与下一步/开始使用按钮位置不变、左右边距与正文同为 28；文案内容不变。本地验证：flutter analyze 零问题；flutter test 24/24 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；用户装新版前仍需先卸载旧版清启动器图标缓存 |
| 2026-12-08 | 图标再直换 + 月份动画 + 编辑页重排 + Bug 大扫除 + 年月弹窗重做 | 用户要求只改 5 处、不动其他东西。① 图标：GitHub 上 9 个图标文件 blob SHA 与本地逐字节比对**全部一致**，本地图标 RGB 不透明、四角纯白、蓝色主体完整（xxxhdpi 非白像素 14197 个），上一轮直换确实落盘；问题只剩启动器缓存。仍按用户要求再做一次直换：源图 1000010738_2_papq.png 直接缩放存各密度（全幅铺满、不做安全区缩放），foreground 432 全幅原图、background 纯白，round 图标同源；近白像素（>=252）归一为纯白。版本 0.1.2+8 → **0.1.3+9**；关于页版本文字由 0.1.0 改为 0.1.3（之前写死未同步）。② 动画：日历切月加 AnimatedSwitcher 淡入+横滑（300ms，方向与翻月方向一致）；日记列表项一次性淡入上浮（EntranceItem，同一 id 只播一次，滚动回来不重播）；全 App 页面跳转统一为 pushPage（淡入+轻微右滑 280ms）；心情芯片选中放大 1.06；FAB 按下缩小 0.92 回弹。③ 编辑页：标题+正文的卡片盒子去掉，改成 Day One 式无边框写作区——日期行改为无边框行（小日历图标+日期+星期+箭头+细分隔线），标题 26 号加粗、正文 17 号行高 1.8，中间只有一条细分隔线；功能（保存/图片/标签/心情/草稿）不动。④ Bug 大扫除（人工通读首页/编辑/详情/设置/提醒/应用锁/备份/引导/插件）：B1 **应用锁从未真正生效**——设置里存了开关和 PIN，但 verifyPin/authenticateBiometric 全 App 无调用，启动直接进首页；修复：新增锁屏页（数字键盘+圆点+解锁按钮+生物识别，6 位输满自动提交，4~5 位点解锁按钮），app.dart _RootGate 改为 ConsumerStatefulWidget，启动时查锁状态（开关开且已设 PIN 才锁），读不到锁状态时不锁、不卡启动；锁屏页本身小屏溢出 28px 的 bug 一并修掉（改可滚动布局）；AppLockService 的 canUseBiometric/authenticateBiometric 由只捕 PlatformException 改为全捕（测试环境缺插件会抛 MissingPluginException）。B2 备份恢复丢图片：restoreJson 没传 imagePaths，恢复的日记全丢图，现已传回（卸载重装后路径失效时详情页/卡片有 errorBuilder 兜底）。B3 详情页图片无 errorBuilder：文件被删/路径失效时渲染异常，现两处（列表图+大图）都加 errorBuilder 占位。B4 详情页创建时间直接 toString 露出微秒，现格式化为“2026年12月8日 20:30”。B5 编辑页草稿竞态：异步读草稿期间用户已开始打字会被覆盖，现只有两处都还空着才恢复草稿。B6 统计页 FutureBuilder 的 future 写在 build 里，每次 rebuild 都重查数据库，现缓存在 initState。B7 关于页版本文字写死 0.1.0（见①，已同步为 0.1.3）。新增锁屏测试 3 条（输对解锁/输错提示不解锁/6 位输满自动提交）。⑤ 年月弹窗重做：纵向单弹窗——顶部当前选中大字标题（28 号主色），年份滚轮在上（150 高，当前年 22 号加粗高亮）、月份 3×4 网格在中、手动输入两框并排在下、底部取消/确定；全部左右边距统一 20、间距一致；校验逻辑修了：只填一格时空的那格用滚轮/点选值补齐（之前清空一格会直接报错），填错红字提示不关闭。本地验证：flutter analyze 零问题；flutter test **27/27 通过**（原 24 条 + 锁屏 3 条）；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；用户装新版前仍需先在旧版里导出 JSON 备份、再卸载旧版清启动器图标缓存 |
| 2026-12-09 | 关掉日历切月动效 | 用户反馈日历切换月份的淡入+横滑动画一点也不好看，要求关掉。只改 mood_calendar.dart：删掉包着星期头+日期格的 AnimatedSwitcher（300ms 淡入+横滑）及其方向字段 _direction / didUpdateWidget，星期头+日期格改回普通 Column，切换月份时直接切换、无过渡动画；左右滑动切月、点年月标题跳月、心情色、今日标记、选中日期的轻微高亮（AnimatedContainer 180ms）全部保留。其他地方的动效（日记列表入场、页面切换、心情芯片、FAB）一律没动。本地验证：flutter analyze 零问题；flutter test 27/27 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-09 | 日历切月平面滑动动效 | 用户反悔了关动效的决定：不要完全没动画，也不要花里胡哨，改成像卡片左滑右滑那种最普通的平面滑动动效。只改 mood_calendar.dart：星期头+日期格包进 AnimatedSwitcher（子项 key 为当前月份），transitionBuilder 只用 SlideTransition（无淡入淡出、无缩放、无旋转）；_direction 字段 + didUpdateWidget 按新旧月份前后定方向（往后翻月新月份从右侧滑入、往前翻月从左侧滑入），进入的月份从一侧滑入、退出的月份向另一侧滑出，两者同向移动；时长 220ms、easeOut；左右滑动切月、点年月标题跳月、点年月选择器跳月都走同一套方向逻辑。选中日期的 AnimatedContainer 轻微高亮（180ms）保留，其他动效（日记列表入场、页面切换、心情芯片、FAB）一律没动。本地验证：flutter analyze 零问题；flutter test 27/27 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-09 | 日历切月滑动方向修正 | 用户反馈上一轮的滑动方向整反了：向左滑时日历应该整体向左走、新月份从右侧进来（标准卡片滑动行为）。定位根因：手势映射是对的（左滑 velocity<0 → 下个月，右滑 → 上个月），_direction 计算也是对的（新月份靠后 → 1）；反在 transitionBuilder 的退场分支——AnimatedSwitcher 会缓存每个子项的过渡 widget，退场时根本不会重新执行 transitionBuilder，所以按 animation.status 区分入场/退场的 SlideTransition tween 在退场时不生效，旧月份被冻结成入场方向的 tween、退场走向与入场同一侧（向右），与手指方向相反。修法：transitionBuilder 改用 AnimatedBuilder 每帧实时求值 + FractionalTranslation（按子项尺寸比例平移，与 SlideTransition 同义；Transform.translate 的 offset 是逻辑像素、不能用）：入场（forward）偏移 = direction×(1-t)，从 +direction 侧滑入原位；退场（reverse）偏移 = -direction×(1-t)，从原位滑向 -direction 侧，两者同向移动。只用平面左右平移，无淡入淡出、无缩放、无旋转，时长 220ms、Curves.easeOut。新增 widget 测试 mood_calendar_slide_test.dart（2 条）：左滑 2026年12月 → 2027年1月，新月偏移在 (0,1)（从右侧入）、旧月在 (-1,0)（向左出）；右滑 → 2026年11月，新月在 (-1,0)（从左侧入）、旧月在 (0,1)（向右出）。测试里还修了一个采样时序坑：fling 返回时月份切换还没构建出来，需先 pump 一帧启动动画、再推进 110ms 采样中途。本地验证：flutter analyze 零问题；flutter test 29/29 通过（原 27 条 + 新 2 条）；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-10 | 每日提醒给了权限也不响（普通安卓手机，非小米） | 用户反馈：提醒“都没有反应，显示授权失败”。定位（逐项核对插件 18.0.1 原生实现 + 本项目代码）：① **主因：Manifest 缺 receiver**——flutter_local_notifications v16 起只在自己 Manifest 里声明 POST_NOTIFICATIONS + VIBRATE，README 要求应用自己声明 ScheduledNotificationReceiver（闹钟到点靠它弹通知）和 ScheduledNotificationBootReceiver（重启后重排）+ RECEIVE_BOOT_COMPLETED；本项目一个 receiver 都没声明，插件 Java 里也没有 registerReceiver：排程调用本身成功（开关保持开启），但闹钟到点后 PendingIntent 广播无人接收、直接被系统丢掉，通知永远弹不出来；② **启动时从不重排**——排程只在设置页拨开关时调一次，应用被杀/强制停止后 AlarmManager 闹钟被清除，下次打开不重排就没了；③ **渠道重要性没设**——AndroidNotificationDetails 默认 defaultImportance，通知只静默躺通知栏、不响铃不横幅不震动；④ **“授权失败”提示来源**——代码里根本没有这四个字，用户看到的只能是设置页 _fail 的“提醒设置失败，请检查通知权限后重试”；旧代码把所有失败吞成一个 bool 统一显示成权限问题，而 false 的来源可能是 init 异常、排程抛异常，与权限完全无关；更严重的是旧代码根本不看通知权限请求的返回结果：用户拒绝权限后排程照样“成功”、开关保持开启（假开启），提醒永远不弹；另插件原生实现里重复请求权限会抛 PlatformException（“Another permission request is already in progress”），快速连点开关时旧代码会撞上。修复：Manifest 补两个 receiver（按插件 README 原文）+ RECEIVE_BOOT_COMPLETED；app.dart _RootGate 启动时读设置、已开启就静默重排（同 id 1001 幂等，不弹权限框）；渠道 importance/priority 均设 high（此前从没有任何通知真正弹出，渠道 'todays_daily' 在用户手机上还没建过，沿用原 id 安全）；ReminderService 改返回 ReminderScheduleResult，明确区分 notificationPermissionDenied（权限被拒）与 schedulingFailed（排程异常），init 与权限请求均改单 flight 防重入；排程前先请求并**检查**通知权限结果，被拒就停下、不排程；设置页按原因给不同提示：权限被拒 → “通知权限未开启，提醒弹不出来，请去设置里打开” + “去设置”按钮（新 MethodChannel todays/app_settings 直通系统应用详情页，MainActivity.kt 原生实现，不引入第三方包，iOS 无实现时 Dart 侧吞掉异常返回 false）；排程异常 → “提醒排程失败，请重试（若反复失败请重启 App）”。另加设置页“测试提醒”入口（10 秒后一次性提醒，走同一闹钟链路，同样分原因提示）。仍用 inexactAllowWhileIdle，不需要精确闹钟权限；正确顺序已写进 reminder_service.dart 注释（以后切 exact/alarmClock：Manifest 声明 SCHEDULE_EXACT_ALARM → requestExactAlarmsPermission → 检查 canScheduleExactAlarms → 未开则 fallback inexact 或提示去设置开“闹钟与提醒”）。小米 HyperOS 电池优化/自启动与本次用户无关（普通安卓），暂不处理。本地验证：flutter analyze 零问题；flutter test 36/36 通过（原 29 条 + 提醒失败分类 3 条 + nextInstance 到点 1 条 + 同日多篇日记回归 3 条，该文件由并行任务加入）；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-10 | 同一天第二篇日记无法保存 | 用户反馈：同一天新建一篇日记后，再新建一篇就没法保存。根因不在日记表——DiaryEntries 没有日期唯一约束、自增 ID，两篇直接入库没问题（复现测试证实）；**根因在心情 upsert**：MoodDao.upsertMood（app_database.dart:314）用 insertOnConflictUpdate，生成的 SQL 是 ON CONFLICT("id")，只针对主键 id，而 DailyMoods 的唯一约束在 date 列上；编辑器打开第二篇日记时 _loadCurrentMood 会预选当天已有心情，保存时再次 setMood 即报 UNIQUE constraint failed: daily_moods.date（内存库复现，报错语句与参数已确认）。且 EditorPage._save 只有 try/finally、没有 catch，异常直接抛到按钮回调、页面停在原地没有任何提示，看起来就是“保存没反应”。修复：① upsertMood 改用 insert(..., onConflict: DoUpdate(..., target: [dailyMoods.date]))，冲突时更新心情/备注/时间，行 id 不变；② _save 加 catch，失败弹 SnackBar“保存失败：$e”；③ _save 开头先停掉草稿定时器，避免它在保存过程中把刚清掉的草稿写回来、下次新建时恢复出上一篇内容。同一问题还波及备份恢复（backup_service.dart:122）和插件 API（plugin_api.dart:126）的 setMood 调用，本次一并修好。其他 insertOnConflictUpdate（AppSettings/PluginRegistry/PluginPermissions/PluginStorage）冲突目标都是主键本身，不受影响。新增 test/same_day_diary_test.dart（3 条，真实内存 Drift 库 + setUpAll 里 overrideForAll 指定系统 libsqlite3.so.0，普通 flutter test 可直接跑）：同一天两篇入库且内容互不覆盖；模拟编辑器流程（第一篇+心情 → 第二篇+复写心情）不抛错、当天心情仍只有一条且为最新值；同一天两次 setMood 只更新一行。本地验证：flutter analyze 零问题；flutter test 36/36 通过（33 条原有 + 新 3 条）；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-10 | 全应用视觉对齐检查 | 用户要求全部页面检查一遍。修了：日历星期头与日期格错位（星期头 7 格无间隔、日期格带 2px 列间距，最右列差约 11px，星期头加 2px 间隔后上下完全对齐）；日记卡片右上角菜单字形右缘差 2px（右移 12→14）；标签 Wrap 加行间距 6；详情页正文卡片内边距 20→16、标签 Chip 改与日记卡片同款（12 号字、紧凑）；引导页“跳过”文字右缘不对齐（按钮右内边距 16→8）、最后一页翻页正文跳动（整行定高 48）；搜索页标签/心情 Wrap 加行间距 8；时光胶囊写信弹窗标题与正文输入框加 12 间距。编辑页、设置页、统计页、关于页、年月弹窗、各类弹窗、锁屏页检查通过未改。本地验证：flutter analyze 零问题；flutter test 36/36 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-10 | 导航层小幅毛玻璃 | 用户要求小幅加毛玻璃、不要大改，让动画图形更通顺。只加在导航层：FAB（GlassFabShell，单层 BackdropFilter sigma 10 + RepaintBoundary，圆角 20，背景半透明主色 0.86）、底部弹出层（showGlassBottomSheet，GlassPanel sigma 18，顶部圆角 20，设置页选项单与提醒时间滚轮改用它）、年月选择弹窗（GlassPanel sigma 16，AlertDialog 本体透明，布局一字未动）；导航栏玻璃已在全部子页面落地（NavGlassBackground + ScrollGlass，滚动越阈值才挂载）。滚动内容（日历、日记列表、编辑器）保持纯色实心卡片，未加任何 BackdropFilter；圆角统一到 20；结构、功能、配色、业务逻辑一律未动。本地验证：flutter analyze 零问题；flutter test 50/50 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-10 | 全功能验证 + 补修 2 个 bug | 用户要求再试一下、确保所有功能都能正常用。全量验证：flutter analyze 零问题；flutter test 50/50 通过（原 36 条 + 新 14 条）；flutter build bundle 产出 kernel_blob.bin。各模块结论：日历、删除/详情、多篇同日展示、心情选择、图片、标签、统计、应用锁、备份恢复、引导页、关于页、插件、启动流程均通过。修了 2 个 bug：① 编辑日记保存必定失败——DriftDiaryRepository.updateEntry 拼 companion 时没传 createdAt，而 DAO 的 replace() 要求全部非空列都在场，任何编辑保存都抛 InvalidDataException，修复为补上 createdAt；② 搜索关键词 + 日期范围时忽略日期范围——有关键词时走全文 search()，日期条件没用上，修复为结果统一再按日期过滤。新增 test/repository_search_test.dart（14 条，真实内存库）。未修的小问题：自定义心情无 UI 入口（Moods.byId 只认 8 预设）、搜索 %/_ 未转义、编辑器图片复制失败无 try/catch、统计页 weekCounts/monthCounts 死代码、关于页版本号硬编码 0.1.3、往年今日无 UI 入口。 | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-11 | 启动图标仍显示不出来，版本号升到 0.1.4+10 | 用户装了 2026-12-10 晚的新版 APK 后反馈图标还是加载不出来。先验尸已交付 APK（run 48578491578）：aapt2 dump badging 查实 versionCode='9' versionName='0.1.3'，自 0.1.3+9 起所有 APK 版本号一直没变过；逐个 PIL 检查 APK 里的图标资源（mdpi/hdpi/xhdpi 48/72/96、foreground 432、background 432）：全部 RGB 不透明、四角纯白、蓝色主体完整（foreground 非近白像素 60566 个），APK 里的图标本身就是对的——问题仍在启动器按包名缓存图标、无版本变化信号时不刷新。修复：源图 1000010738_2_papq.png 直接按各密度全幅缩放重生成全部启动图标（不做安全区缩放、不做居中裁切），foreground 用原图全幅 432、background 纯白 432，round 图标同源；近白像素（>=252）归一为纯白；逐个 PIL 复验（全部 RGB、四角纯白、主体完整）；iOS AppIcon 19 个尺寸同源重生成；assets/app_icon_source.png 同步更新。版本号 pubspec 0.1.3+9 → **0.1.4+10**（versionCode 10，逼启动器刷新缓存）；关于页写死版本号同步改为 0.1.4。本地验证：flutter analyze 零问题；flutter test 50/50 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；用户装新版前仍需先导出 JSON 备份、卸载旧版清启动器图标缓存、再装新版、导入备份 |
| 2026-12-11 | 每日提醒仍不通知、甚至崩溃（紧急复查） | 用户装了 2026-12-10 晚的新版 APK 后反馈：权限都给了，定时通知还是不出来，最后还崩溃了。复查结论：① 上一轮的 Manifest receiver 修复确实已进 APK（aapt2 dump xmltree 核实两个 receiver 与 RECEIVE_BOOT_COMPLETED 都在，versionCode 9）；② 通知小图标是主因之一——之前 AndroidInitializationSettings 用的是 '@mipmap/ic_launcher'（全彩 RGB 图，无透明通道），Android 要求通知 small icon 必须是 alpha-only 纯白剪影；部分机型上 notify() 会因小图标无效抛 IllegalArgumentException，而那次调用发生在 ScheduledNotificationReceiver.onReceive 里、没有任何 try/catch，异常直接杀掉 App 进程：表现就是“闹钟到点通知不出来，App 还崩溃了”。修复：新增专用通知图标 res/drawable-*/ic_notification.png（纯白时钟剪影 + 透明底，5 个密度，PIL 生成并校验：RGBA、非白不透明像素 0 个），ReminderService.notificationIcon 改为 '@drawable/ic_notification'（测试锁死该约定），通知图标与正在反复替换的启动图标彻底解耦；③ 设置页 _ReminderTile._apply 之前没有 try/catch，读/写设置库抛异常时会直接从开关 onChanged / 时间选择器的异步回调逃出去（未处理异常），现在整个包 try/catch，统一转 schedulingFailed、回滚 UI 并提示；④ 其余链路逐项核对无问题：测试提醒用独立 id 1002、不覆盖每日提醒 1001；启动重排已包 try/catch；MethodChannel 去设置与 iOS 无实现均已吞异常；时区解析（timeZoneName 直取失败时按 UTC 偏移匹配）与 nextInstance 边界均有测试覆盖；插件原生侧 scheduleNextNotification 只捕 ExactAlarmPermissionException，receiver 里其他异常仍会杀进程——这是插件行为，Dart 侧无法改，已在注释里记下。新增 5 条回归测试（图标约定、非法时间字符串不抛、并发两次测试提醒不抛、目标前 1 秒排今天、时区解析不抛）。本地验证：flutter analyze 零问题；flutter test 55/55 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-11 | 启动图标仍有问题：绕开自适应图标层，改用普通 PNG 图标 + 升 0.1.5+11 | 用户装 0.1.4 后仍反馈图标有问题（且反馈距发包仅 20 秒，基本没来得及按卸载重装流程安装）。重新验尸 0.1.4 版 APK（run 48718463172）：aapt2 dump badging 确认 versionCode 10 / 0.1.4；application icon 指向 res/BW.xml（anydpi-v26 自适应图标）；自适应 XML 链路本身结构正确（background→ic_launcher_background，foreground→ic_launcher_foreground）；解包逐个 PIL 检查 7 个图标文件全部正常（5 个密度 ic_launcher.png + foreground 432 + background 纯白，全部 RGB 不透明、四角纯白、带蓝色主体，0 透明像素、0 纯黑像素）；APK 里不存在名为 icon.png 的文件。按自适应规则把 background+foreground 合成渲染并分别加圆形/圆角矩形遮罩亲眼看过：显示正常，就是蓝日历+铅笔白底图，遮罩后主体仍完整（蓝像素 39352 个，87% 落在中心安全区内）。结论：0.1.4 版 APK 里的图标文件本身没问题；用户逆向提取到的空白/黑白图很可能是旧版 APK 的透明前景或纯白背景文件，或其工具把哈希命名的 res 文件重命名后看错了层；真正的显示问题仍只能是启动器缓存（版本号自 0.1.3 起多版未变，0.1.4 才升到 10）叠加自适应图标这一层不确定性。决定性改动：彻底绕开自适应图标层——删除 android/app/src/main/res/mipmap-anydpi-v26/ 整个目录（ic_launcher.xml、ic_launcher_round.xml、foreground、background 共 4 个文件），AndroidManifest 的 android:icon 与 android:roundIcon 均改为指向 @mipmap/ic_launcher（各密度普通 PNG，直接用源图全幅缩放生成）；全项目已无任何 ic_launcher_round / anydpi 引用。版本再升：pubspec 0.1.4+10 → 0.1.5+11（versionCode 11），关于页写死版本号同步改为 0.1.5。本地验证：flutter analyze 零问题；flutter test 55/55 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；用户装新版前仍需先导出 JSON 备份、卸载旧版清启动器图标缓存、再装新版、导入备份 |
| 2026-12-11 | 图标清晰化 + 应用内日志系统（升 0.1.6+12） | 用户反馈 0.1.5 图标显示太糊，并要求加日志系统排查通知仍不响。图标：源图 1000010738_2_papq.png 实测 1254×1254 RGB，本来就是高清图；糊的原因是原图主体边缘偏柔、留白较多，缩到启动器小尺寸时细节被抗锯齿吃掉，且 xxxhdpi 之前只有 192×192，启动器放大时更虚。处理：近白背景（>=252）归一为纯白，源图 2 倍 LANCZOS 高质量放大到 2508 后 UnsharpMask 锐化（radius 2.2、percent 85），再逐密度 LANCZOS 缩小并轻微锐化生成普通 PNG 启动图标（保持已删除的自适应图标层不恢复）；mdpi/hdpi/xhdpi/xxhdpi 为 48/72/96/144，xxxhdpi 提升到 512×512 供启动器超采样；assets/app_icon_source.png 同步更新为锐化版；逐个 PIL 复验全部 RGB 不透明、四角纯白、蓝色主体完整。日志系统：新增 lib/infrastructure/logging/app_logger.dart，默认自动记录 Flutter 框架错误（FlutterError.onError）、平台层错误（PlatformDispatcher.onError）、未捕获异步异常（runZonedGuarded），以及提醒全链路关键节点（插件 init、通知权限请求与结果、scheduleDaily/ensureScheduled/sendTestReminder/cancelDaily 的调用参数、目标时间、成功/失败与异常、启动重排、设置页开关与测试提醒入口）；每条带时间戳与 INFO/WARN/ERROR 级别，不记录日记正文。只保留最近 1000 条环形覆盖最旧的，持久化到应用支持目录 todays_logs.txt（串行队列 + 临时文件原子替换），重启后仍可导出之前的日志；日志本身所有入口吞异常，不影响启动与排程。导出入口为隐藏连点：设置页“关于”区应用名称 Todays 连续点超过 5 次（第 6 次，3 秒窗口）触发，点不够不触发也不提示；触发后经 MethodChannel todays/log_export 调 Android SAF ACTION_CREATE_DOCUMENT 打开系统文件管理器，由用户选择保存位置写入 todays_logs_时间戳.txt，保存成功/取消/失败均 SnackBar 提示；原生实现在 MainActivity.kt（onActivityResult 回传 saved/cancelled/failed），不引入第三方包，iOS 无实现时 Dart 侧吞异常返回失败。版本 pubspec 0.1.5+11 → **0.1.6+12**，关于页版本号同步 0.1.6。新增 test/app_logger_test.dart 6 条（环形上限、load 裁剪、连点第 6 次触发、间隔超时重置、持久化重启读回、超上限文件只保留最近）。本地验证：flutter analyze 零问题；flutter test 61/61 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-11 | 通知混淆根治 + 引导入口 + 日志反馈 + 标准自适应图标（升 0.1.7+13） | 用户导出 0.1.6 日志后定位通知真因：第一次排程成功，之后测试提醒/取消/再排程均抛 `Missing type parameter`，堆栈落在 flutter_local_notifications 的 `loadScheduledNotifications` / Gson `TypeToken`；根因是 release R8 混淆剥掉泛型签名。修复：新建 `android/app/proguard-rules.pro`，保留 `com.dexterous.flutterlocalnotifications.**`、`com.google.gson.**`、所有 `TypeToken` 子类及 `Signature` / `*Annotation*` / `EnclosingMethod` / `InnerClasses` 属性；`android/app/build.gradle` release 显式写明 `minifyEnabled true`、`shrinkResources true` 与 `proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro'`（Flutter Gradle 插件原本也会启用并引用该文件），不关闭混淆。资源收缩风险一并处理：新增 `res/raw/keep.xml` 保留按字符串查找的 `@drawable/ic_notification` 及启动/自适应图标各层。设置页“关于”卡片新增“查看新手引导”行，复用现有 4 页引导，看完返回设置页；日志导出触发区为关于卡片头部整行（图标+名称+版本，纵向内边距加大），连点第 3 次起 SnackBar 提示还差几次、第 6 次提示“正在打开日志导出…”，保持 6 次触发与 3 秒间隔重置。图标按标准重做：源图主体裁出后重新居中（修正偏右），恢复 `mipmap-anydpi-v26` 自适应图标（纯白背景层 + 透明前景层，主体 228×208px / 57dp，位于 66dp 安全区内、约占启动器可见区 79%），Android 13+ 用 `mipmap-anydpi-v33` 增加 monochrome 单色层；各密度普通与 round PNG 兜底为标准 48/72/96/144/192，主体居中约占 72%；Manifest `roundIcon` 指向 `@mipmap/ic_launcher_round`。13 个图标 PNG 逐个 PIL 复验尺寸、模式、主体包围盒与中心，圆形/圆角方形启动器裁切预览已生成。版本 pubspec 0.1.6+12 → **0.1.7+13**，关于页同步 0.1.7。本地验证：flutter analyze 零问题；flutter test 61/61 通过；flutter build bundle 产出 kernel_blob.bin（65,133,992 字节） | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-11 | 指纹解锁修复 + 锁屏界面重做 + 图标按日历居中（升 0.1.8+14） | 用户反馈应用锁指纹识别没反应、调不起来，且 PIN 输入界面丑、风格与软件不一致；另反馈图标串位（整体图案居中导致日历偏左）。指纹根因三处叠加：① MainActivity 继承普通 FlutterActivity，而 local_auth 安卓端要求 FlutterFragmentActivity，否则 authenticate 直接返回 ERROR_NOT_FRAGMENT_ACTIVITY、系统指纹弹窗根本调不起来；② 旧代码把一切失败吞成 false 且不记日志；③ 锁屏用一次性标记挡住指纹按钮重试，自动尝试失败后点按钮也没反应。修复：MainActivity 改继承 FlutterFragmentActivity；Manifest 显式声明 USE_BIOMETRIC + USE_FINGERPRINT；AppLockService 新增 checkBiometric（isDeviceSupported/canCheckBiometrics/getAvailableBiometrics，区分可用/未录入/不支持/出错）与分类返回的 authenticateBiometric（success/cancelled/notAvailable/lockedOut/error，biometricOnly+stickyAuth），全过程记入应用日志（biometric 类别，只记事件/类型/结果/错误码，不记生物特征）；锁屏首帧后自动调指纹，失败可点键盘左下角指纹键重试，未录入/不支持时明确提示回退密码。锁屏按 Todays 风格重做：纯色背景、PlainCard 实色圆角卡片承载 PIN 圆点、主色 tint 图标盒、实色面数字键盘（圆角 18+细边框、无 BackdropFilter）、指纹键在键盘左下角、输错圆点变红抖动+震动、深色模式适配。图标改以日历本体为参考居中（日历中心对准图标中心，铅笔向右自然延伸）：自适应前景层、各密度普通/round 兜底、monochrome 层全部重新生成，PIL 复验前景日历中心 (216.4,215.7) 对准 432 画布中心、legacy 192 日历中心 (95.7,95.8) 对准中心 96，圆形/圆角方形遮罩预览确认铅笔完整不被裁。新增 test/app_lock_biometric_test.dart 7 条（可用/未录入/不支持/成功/取消/LockedOut/NotEnrolled 分类），锁屏测试视口改为手机竖屏 360×800；pubspec dev_dependencies 显式声明 local_auth_platform_interface 供测试替身用。版本 pubspec 0.1.7+13 → **0.1.8+14**，关于页同步 0.1.8 | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-11 | 锁屏四处小改：指纹弹窗中文 + 圆点按位数 + 输完自动验证 + 圆点居中（升 0.1.9+15） | 用户认可新锁屏界面，提四处：① 系统指纹弹窗里出现英文，要求全中文——根因是 authenticate 没传 authMessages，插件用英文默认值（Cancel/Verify identity 等）；修复为传入 AndroidAuthMessages（signInTitle 指纹解锁、biometricHint 请验证指纹、biometricNotRecognized 指纹未识别请重试、biometricSuccess 验证成功、biometricRequiredTitle 需要先录入指纹、cancelButton 取消、deviceCredentialsRequiredTitle/SetupDescription、goToSettingsButton 去设置、goToSettingsDescription 全中文）与 IOSAuthMessages（cancelButton 取消、localizedFallbackTitle 使用密码、goToSettingsButton/Description、lockOut 全中文）；两个平台包 local_auth_android/local_auth_darwin 显式声明为直接依赖。② 圆点数量等于密码位数（4 位 4 个、5 位 5 个）——之前固定 6 个；PIN 只存哈希看不出位数，新增 SettingKeys.appLockPinLength，setPin 时存位数，锁屏按位数画圆点；旧版本设的 PIN 没存位数时先按 6 个显示、输满 4 位起逐位静默校验、首次解锁成功后 verifyPin 回填位数，之后圆点即与位数一致。③ 删掉底部全宽“解锁”按钮，输满位数自动验证，错了变红抖动清空重输。④ 圆点在 PlainCard 盒子里偏上——之前圆点行下还有 12 间距+20 高错误文案区，视觉重心被顶上去；改为固定高 72 的 Stack，圆点盒内正中间垂直居中，错误文案贴盒底，出现时不顶偏圆点。其他锁屏样式未动。测试更新：锁屏测试去掉点“解锁”按钮，新增圆点数量（4/5 位）、5 位输满自动验证、无解锁按钮断言；指纹测试新增弹窗文案全中文断言。版本 pubspec 0.1.8+14 → **0.1.9+15**，关于页同步 0.1.9。本地验证：flutter analyze 零问题；flutter test 71/71 通过；flutter build bundle 产出 kernel_blob.bin（65,164,160 字节） | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-12 | 精确闹钟 + 电池豁免 + 设置页视觉对齐 + 自定义通知（升 0.1.10+16） | 用户要求提高通知权限/可靠性、统一设置页图标按钮大小，并把“测试提醒”改为可写内容的“自定义通知”。通知：Manifest 声明 SCHEDULE_EXACT_ALARM 与 REQUEST_IGNORE_BATTERY_OPTIMIZATIONS；MainActivity 的 todays/app_settings 通道新增 getReminderPermissionStatus（AlarmManager.canScheduleExactAlarms / PowerManager.isIgnoringBatteryOptimizations，旧系统返回已满足）、openExactAlarmSettings（ACTION_REQUEST_SCHEDULE_EXACT_ALARM，厂商无入口时退应用详情）、openBatteryOptimizationSettings（ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS，失败退电池优化列表/应用详情）；Dart 侧 ReminderPermissionStatus 封装状态与跳转，iOS/无通道吞异常返回未知。ReminderService 每次排程前读取并记录精确闹钟、电池豁免状态和实际模式：已授权用 exactAllowWhileIdle，未授权/未知降级 inexactAllowWhileIdle，精确排程抛异常时立即普通模式重试；每日提醒与自定义通知共用同一渠道 todays_daily、白色小图标和降级逻辑。设置页提醒区新增“精确闹钟”“电池优化”状态行（已开启显示对勾标识，未开启显示普通模式/可能延迟说明和“去开启”按钮），从系统设置回前台自动刷新，精确闹钟刚开启且每日提醒已开时自动按精确模式重排。视觉对齐：AppTheme 新增统一规格（IconBox 44×44/圆角14/字形22，设置行最小高64/上下内边距10，右侧控件区高44，箭头20，普通按钮高48/圆角16，行内紧凑按钮高36/圆角12）；IconBox 改用主题常量；设置行右侧值+箭头、开关（52×44 占位）、状态按钮、已开启标识统一组件；关于行副标题改单行同高；选项单对勾22并固定占位；主题统一 Filled/Outlined/Text 按钮尺寸、Switch tap target、ListTile 行高64/标题16/副标题13/标题间距12；顺带对齐插件页开关占位、胶囊页箭头与“已读”标识、编辑页加图图标22。自定义通知：删除测试提醒入口与 sendTestReminder，设置页改为“自定义通知”，底部玻璃表单可填可选标题（40字）和必填正文（200字），SegmentedButton 选择立即发送（3秒后）或定时发送（复用滚轮选时间，今天已过自动明天，表单显示今天/明天）；每条用不同通知 id 避免互相覆盖，日志只记标题/正文长度、时间、模式和结果，不记正文。版本 pubspec 0.1.9+15 → **0.1.10+16**，关于页同步 0.1.10。新增/更新测试：精确模式选择、未授权/未知降级、精确失败降级判断、自定义正文为空、定时今天/明天、设置页状态展示/去开启/回前台自动重排、图标盒/按钮/箭头/开关尺寸、自定义通知立即与定时发送。本地验证：flutter analyze 零问题；flutter test 79/79 通过；flutter build bundle 产出 kernel_blob.bin（65,218,152 字节） | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；强制停止应用仍是系统硬限制，精确闹钟与电池豁免不能突破 |
| 2026-12-12 | 多语言适配：简体中文 / English（升 0.1.11+17） | 用户要求做多语言适配。方案为轻量手写本地化（不用 gen-l10n 代码生成，CI 可直接构建）：新增 lib/l10n/app_strings.dart，AppStrings 类以字段/方法提供约 247 条文案，中英各一份文案表（key 一一对应），LocalizationsDelegate 接入 MaterialApp，与 flutter_localizations 的 Material/Cupertino 委托并存；无 delegate 时回退中文（旧测试直接 pump 页面不受影响）；非 Widget 层（通知渠道/默认正文、指纹弹窗、备份分享、插件运行日志）用 AppStrings.current，语言确定/切换时同步。加新语言只需再写一份文案表并登记 delegate 与 supportedLocales。语言选择：SettingKeys.language（system/zh/en）持久化，localeProvider（null=跟随系统）驱动 MaterialApp.locale，设置页“外观”分组主题行下新增“语言”行，底部选项单选跟随系统/简体中文/English，切换立即生效不用重启；切换时若每日提醒已开启，顺手用新语言文案重排。覆盖范围：首页日历/星期表头/年月标题、心情名（预设按 id 本地化，自定义心情与标签为用户数据原样）、日记编辑/详情/搜索、统计、时光胶囊、设置/关于、插件管理（含权限名/描述）、新手引导、锁屏与指纹弹窗、弹窗/底部表单/SnackBar、通知渠道名与默认提醒正文（自定义通知用户内容原样）；日期/星期/月份按语言格式化（中文“2026年12月6日”“2026年 12月”，英文“Dec 6, 2026”“Dec 2026”，intl DateFormat）。日志内容与注释保持中文。版本 pubspec 0.1.10+16 → **0.1.11+17**，关于页同步 0.1.11。新增 test/localization_test.dart 2 条（中英文案与日期格式、设置页英文显示并切换到中文且持久化）。本地验证：flutter analyze 零问题；flutter test 81/81 通过；flutter build bundle 产出 kernel_blob.bin（65,308,208 字节） | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-12 | 订阅付费框架：7 天试用 + 付费墙 + 只读模式 + Play Billing 结构（升 0.1.12+18） | 用户定商业模式：纯订阅月付/年付（占位价 $4.99/月、$29.99/年），7 天免费试用全功能，试用过期未订阅只读（能看旧日记、能导出备份，不能写/改/删与写入类功能），不做登录、权益绑谷歌账号靠商店恢复购买。权益层：新增 lib/infrastructure/subscription/entitlement.dart，EntitlementService 统一状态机（notStarted/trial/subscribed/expiredReadOnly），功能入口只看 EntitlementState.canWrite；试用首次启动（引导完成）开始并持久化开始时间，防改表用“上次见到的最大时间”取有效时间，往回调表不能延长试用；订阅到期按交易时间+1月/1年估算并持久化（in_app_purchase 不回传 Play 到期时间，正式精确到期需服务端 RTDN 校验，代码已注明）。支付结构：官方 in_app_purchase ^3.2.3 接 Google Play Billing，商品 id 占位 todays_pro_monthly / todays_pro_yearly，7 天试用为商店后台优惠配置；购买流、恢复购买、启动静默恢复、acknowledge（completePurchase）齐全，商店不可用/商品未配置时优雅降级本地试用计时、价格显示占位价，不崩；Manifest 显式声明 com.android.vending.BILLING。付费墙 lib/presentation/subscription/paywall_page.dart 按 Todays 风格（实色卡片、圆角18、按钮高48、中英文文案）：试用状态/剩余天数、功能清单、年付（更划算）/月付两档可选、订阅/恢复购买/条款（试用结束自动续费可随时取消）；首次启动引导后展示一次（升级老用户补展示一次），设置页顶部新增“Todays 订阅”状态行，试用剩 ≤2 天或只读时首页横幅提示。过期打开应用（过锁屏后）先到付费墙拦截页，可点“只读进入”。只读锁定：新建日记 FAB、日记卡编辑、详情编辑/删除、编辑页保存兜底（含心情记录）、时光胶囊写信、自定义通知、插件管理、备份恢复，点到弹付费墙，订阅成功后放行当次操作；不锁：首页/详情/搜索/统计查看、备份导出、每日提醒与精确闹钟/电池豁免设置、应用锁、主题/语言、查看引导。开发解锁：设置页关于卡片 Todays 行长按切换开发者模式（与连点6次导出日志不冲突），开启后权益视为已订阅并持久化，订阅行与付费墙明示状态。版本 pubspec 0.1.11+17 → **0.1.12+18**，关于页同步 0.1.12。新增 test/entitlement_test.dart 7 条（状态机、试用计时、防改表、商店降级占位价、购买成功确认与离线判断、过期恢复、取消提示、开发者模式）与 test/paywall_test.dart 4 条（试用状态/占位价/两档选择/恢复入口、英文文案、过期拦截只读进入、guardWrite 拦截与开发者模式放行）。本地验证：flutter analyze 零问题；flutter test 92/92 通过；flutter build bundle 产出 kernel_blob.bin（66,177,888 字节） | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；商店后台仍需用户在 Play Console 建订阅商品与 7 天试用优惠后真支付才通 |
| 2026-12-12 | 设置标题/副标题、弹窗提亮、订阅页一屏滑动卡、手动激活试用、关于联系我们（升 0.1.13+19） | 设置分组标题“TODAYS订阅”改为“订阅”（行内 Todays 订阅不变）、“提醒与隐私”改为“隐私”，外观/记录不动；各功能行统一一行简短副标题，自定义通知移到提醒时间正下方；关于顺序为版本、联系我们（mailto info@kusteo.com，主题 Todays 反馈，无邮件应用友好提示）、查看更多（直达官网、副标题不显示网址）、查看新手引导。GlassPanel 面色提亮至接近不透明（亮白/深 #242426，0.96），底部表单与弹窗遮罩变浅，选项单选中态加浅底色，解决语言/主题弹窗发暗发灰。订阅页按大型软件一屏范式重做：简洁标题与价值主张、年付/月付方形卡横向并列可左右滑动（年付更划算徽标、选中边框底色、指示点）、核心权益三条、底部确认购买主按钮与恢复订阅次按钮、条款小字，删“继续使用”只保留右上角原有叉（过期拦截点叉只读进入）。7 天试用改手动激活：打开应用/引导后不自动倒计时，未激活只读浏览并提示去激活，点击确认当天起算并持久化，过期不能重复激活，开发者长按解锁不变。版本 0.1.12+18 → **0.1.13+19**，关于页同步 0.1.13。本地验证：flutter analyze 零问题；flutter test 95/95 通过；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证 |
| 2026-12-12 | 订阅页三卡 + 爱发电激活码入口（升 0.1.14+20） | 订阅页改三张方形卡横向滑动（7 天免费试用/月付/年付）：未激活默认选中试用卡、试用结束变灰不可选标注“试用已结束”、年付更划算；底部确认按钮文字随卡变化（开始 7 天免费试用/确认订阅），恢复订阅为按钮下方小字，保留右上角叉、无继续使用。爱发电渠道（默认开，Play 构建关渠道开关，政策原因已注释）：月付 ¥6/31 天、年付 ¥60/365 天（折合每月 ¥5）卡片展示，文案写清爱发电付款到期手动续费不自动扣款，Play 渠道显示商店价并写明谷歌订阅自动续费。新增输入激活码入口（粘贴容错：去空白/连字符转大写、格式定位提示、错误码明确中英文提示、异设备转移到本机、订单号恢复、卸载重装/换机恢复说明）与去爱发电购买入口（主页 https://afdian.com/a/Cr4sh，方案隐藏先链主页）。接口版本化 /api/v1/activate|status|restore|config，后台默认 https://api.kusteo.com 可配置常量；远程配置（链接/价格/维护公告/最低版本/server_time）拉取失败本地兜底不阻塞。权益合并试用/谷歌/激活码/开发者取最晚到期，UTC 存储本地展示，max-seen 防改表 + server_time 锚点校准，本地到期+3 天宽限（后台确认 expired/revoked/transferred 才降级），status 节流 6 小时+失败指数退避，超时 10 秒（config 5 秒），日志不记激活码/token。设备标识随机 UUID 持久化。深链 todays://activate?code= 解析+订阅页预填已实现，平台接线（intent-filter/URL scheme）待真机验证预留；到期提醒入口注释预留。http 用 dart:io HttpClient 未加依赖。版本 0.1.13+19 → **0.1.14+20**，关于页同步 0.1.14。本地验证：flutter analyze 零问题；flutter test **120/120 通过**（原 95 + 激活码/三卡/远程配置/宽限/校准/退避/深链等 25）；flutter build bundle 产出 kernel_blob.bin | **已验证通过并推送 GitHub**：APK 由 GitHub Actions 构建，本地不验证；激活码后台与爱发电方案公开后需联调（后台须按无空格无连字符大写规范化比对激活码） |
| 2026-12-12 | 后台正式上线 + API 域名切换（升 0.1.15+21） | 激活码后台已部署上线（Cloudflare Worker todays-backend + D1 todays-db，免费额度，管理后台 https://afdian.kusteo.com/admin，备用 https://afdian.471223.xyz/admin）。App 后台基础地址由占位 https://api.kusteo.com 改为正式 API 域名 https://api.afdian.kusteo.com（备用 https://api.afdian.471223.xyz 同一 Worker，health 已验证 ok；正式域名证书签发中）。远程配置/深链/文案无其他旧地址需改。版本 0.1.14+20 → **0.1.15+21**，关于页与 currentVersion 同步 0.1.15 | 本地验证后推送 GitHub，APK 由 GitHub Actions 构建 |
| 2026-12-12 | 订阅页整理 + 隐私行隐藏 + 去新手引导入口（升 0.1.16+22） | 订阅页删独立“去爱发电购买激活码”按钮，月付/年付确认按钮文案改“去爱发电购买”直接跳爱发电（Play 渠道仍“确认订阅”走谷歌）；恢复订阅与输入激活码改底部次级入口卡两行（图标+标题+副标题+箭头：已有兑换码在此开通 / 换手机后恢复已激活权益，Play 为恢复已购订阅），恢复走恢复/转移模式弹窗。设置隐私：精确闹钟已开启、电池优化已豁免时对应行隐藏不占位。关于删“查看新手引导”行（首次启动引导保留）。版本 0.1.15+21 → **0.1.16+22** | 本地验证后推送 GitHub，APK 由 GitHub Actions 构建 |
| 2026-12-13 | 后台下发接入 + 协议隐私 + 订阅卡左排（升 0.1.17+23） | 公告条（可关闭、内容哈希持久化、变化才再显示、离线不挡）；版本检查（低于最低版本强制更新页、后台文案优先、跳官网、保留导出入口，非强制新版设置关于区提示）；深链 todays://activate?code= Android intent-filter + MainActivity 冷/热启动、iOS URL scheme + AppDelegate，打开订阅页预填；价格/爱发电链接读 config 失败回退 ¥6/¥60（验证已有）；订阅到期前 3 天横幅可关闭当天、过期只读说明原因。首次启动协议同意流程（老用户未同意也弹、版本+时间持久化、不同意停留+退出），用户协议与隐私政策按大厂标准结构 zh+en 全文（定义/付费退款/行为规范/知识产权/信息表/权限清单/第三方/权利/未成年人/免责/变更/争议），重要条款加粗，设置关于加隐私政策与用户协议行。订阅卡改从左到右等宽横排不强制居中，试用激活/结束后移除试用卡只剩月付/年付，未激活三张默认试用、移除后默认年付。全站视觉对齐检查（边距 20、横幅与内容对齐、卡片内边距）。版本 0.1.16+22 → **0.1.17+23**，关于页与 currentVersion 同步。本地验证：flutter analyze 零问题；flutter test **128/128 通过**（新增 remote_features 8 条：配置解析/版本比较/公告哈希/深链/协议同意与不同意/英文隐私；订阅卡数量排列更新旧测试）；flutter build bundle 产出 kernel_blob.bin（66,395,880 字节） | 本地验证后推送 GitHub，APK 由 GitHub Actions 构建，深链与协议流程待真机验证 |
| 2026-12-13 | 对齐+协议去盒+横幅统一+动画骨架（升 0.1.18+24） | 全站视觉对齐再查（边距 20/卡片内边距 16/图标盒/基线/按钮，订阅页图标盒统一 72 圆角 20 与锁屏协议页一致，日记卡内边距走常量）；用户协议与隐私政策全文页去掉卡片盒子，文字直接排在页面背景上（章节标题层级+段落间距+加粗保留），协议同意页入口行去盒。公告条与到期/试用/只读提醒统一 AppBanner 一套规格（圆角 18、内边距左16右8上下12、36 图标盒、关闭 36×36 右上角、深浅色协调），出现/关闭带淡入上浮+高度动画。动画补齐：新增 motion.dart（骨架屏灰色占位卡微光 shimmer 按真实卡尺寸——主页日记列表/统计/搜索结果/胶囊/插件/详情加载处，订阅页无加载态不加假骨架；AnimatedAppear；PressableScale 卡片按压；列表入场错开 40ms；弹窗淡入缩放；页面转场与主题切换过渡；全部尊重系统减少动态效果）。版本 0.1.17+23 → **0.1.18+24**，关于页与 currentVersion 同步。本地验证：flutter analyze 零问题；flutter test **133/133 通过**（新增 motion_banner 5 条：横幅规格/关闭收起/骨架渲染/减少动态/协议无盒）；flutter build bundle 产出 kernel_blob.bin（66,429,536 字节） | 本地验证后推送 GitHub，APK 由 GitHub Actions 构建 |
| 2026-12-13 | 恢复/转移失败修复（升 0.1.19+25） | 用户日志激活与恢复均 ActivationError.unknown：后台未映射错误码（code_expired/order_not_found/transfer_limit/transfer_cooldown/code_wrong_app/app_not_found/app_disabled/server_misconfigured）此前全落 unknown 笼统提示，现 App 全部映射并加 zh+en 细化提示（过期/订单未关联/转移上限/冷却/跨应用/服务不可用/服务器异常，限流提示等 10 分钟）；请求显式带 app=todays（activate/restore/status/config）；成功响应容错解析（access_token/expiresAt/plan 别名）；日志记录后台 error 码与 HTTP 状态（不记码原文/token）便于定位。后台：存量码 app_id 空值/大小写容错归一（rowAppId，避免误判 code_wrong_app）；限流只计猜码类失败（code_not_found/order_not_found），业务失败不再锁成 rate_limited；成功清设备+IP 两把计数（同 WiFi 另一台手机不被误锁）。版本 0.1.18+24 → **0.1.19+25**。本地验证：flutter analyze 零问题（promo 截图测试 lint 除外，非本次）；activation+paywall 测试全过；flutter build bundle 成功；后台测试 62/62（新增 restore-fix 4 条） | 本地验证后推送 GitHub，APK 由 Actions 构建，后台 dist 需部署 |
