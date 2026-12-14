# Todays

**用日历记录时间，用颜色记录心情，用文字记录生活。**

Todays 是一款免费、开源、本地优先的个人日记与心情日历 App（Flutter，Android 优先）。
全部功能免费开放：没有账号、没有订阅、没有付费墙，也不上云——你的日记只保存在自己的手机里，
离线也能完整使用。

> **维护状态**：原作者不再持续维护本项目，现已完整开源（MIT 许可证）。
> 欢迎任何人通过 Issue 报告问题、通过 Pull Request 参与维护——
> 修 bug、加功能、补翻译、改文档都非常欢迎。贡献方式见 [CONTRIBUTING.md](CONTRIBUTING.md)。

- 官网：https://projects.kusteo.com/todays
- 下载：见官网，或本仓库的构建产物（GitHub Actions `Build APK`）
- 联系：info@kusteo.com
- 许可证：[MIT](LICENSE)

## 截图

| 首页：心情日历与日记 | 指纹解锁 | 年度回顾 | 插件管理 |
| --- | --- | --- | --- |
| ![首页](https://projects.kusteo.com/todays/assets/promo_home.png) | ![锁屏](https://projects.kusteo.com/todays/assets/promo_lock.png) | ![统计](https://projects.kusteo.com/todays/assets/promo_stats.png) | ![插件](https://projects.kusteo.com/todays/assets/promo_plugin.png) |

## 功能

- **心情日历**：八种心情、八种颜色，一年心情一目了然；点任意一天查看当天的日记。
- **日记**：一天可写多篇，支持标题、正文、图片、标签；干净的无边框写作页，草稿自动保存。
- **搜索**：按关键词与日期查找日记。
- **年度回顾与统计**：年度心情图、分布与趋势，全部在本机计算。
- **时光胶囊**：写一封给未来自己的信，到期开启。
- **每日提醒**：定时提醒 + 自定义通知内容，支持精确闹钟与电池优化豁免引导。
- **应用锁**：PIN + 指纹解锁（`local_auth`），PIN 以哈希形式保存在本机。
- **备份与恢复**：JSON 备份导出/导入、Markdown 导出；换手机不丢数据。
- **JavaScript 插件**：导入自己写的 `.js` 插件扩展功能（见下方「插件系统」）。
- **外观与语言**：浅色 / 深色 / 跟随系统；中文 / English / 跟随系统，即时切换。
- **日志导出**：设置页关于卡片连点 6 次可导出运行日志，方便排查问题。

## 数据与隐私

- 所有日记、心情、标签与图片只保存在应用的本机私有存储（SQLite + 应用私有目录）。
- 没有账号系统，没有服务器同步，没有广告与广告追踪；核心功能完全离线可用。
- 唯一可能联网的是插件：默认关闭，开启后也只能访问用户逐个批准的 https 域名，
  本机与内网地址会被拦截；插件的 API Key 只保存在本机。
- 卸载应用或清除数据会删除本机日记，请提前在设置里导出备份。

## 技术栈

| 层 | 选型 |
| --- | --- |
| UI 框架 | Flutter 3.24.5（stable）+ Dart 3.5 |
| 本地数据库 | SQLite + Drift（`drift` + `drift_flutter`） |
| 状态管理 | Riverpod（`flutter_riverpod`） |
| 本地通知 | `flutter_local_notifications` + `timezone` |
| 生物识别 | `local_auth` |
| 图片 / 文件 | `image_picker`、`file_picker`、`share_plus`、`path_provider` |
| JS 插件运行时 | QuickJS（`flutter_js`），经 Runtime Adapter 隔离 |
| 其他 | `intl`、`crypto`、`url_launcher`、`shared_preferences` |

## 本地构建

环境要求：

- Flutter **3.24.5**（stable）/ Dart 3.5（与 CI 一致，见 `.github/workflows/build-apk.yml`）
- JDK **17**
- Android SDK（构建 Android 时）

```bash
git clone https://github.com/HelloTrys/Todays.git
cd Todays
flutter pub get
flutter analyze        # 应为 No issues found
flutter test           # 全部测试通过
flutter run            # 连接设备/模拟器调试运行
flutter build apk --release   # 构建 Android 发布包
```

签名说明：

- 本地构建默认使用 debug 签名，可直接安装调试。
- 官方发布包使用固定发布签名（keystore 仅存于维护者的 GitHub Secrets，不在本仓库内），
  因此官方新版可覆盖安装旧版。自行构建的包签名不同，安装前需先卸载官方版（请先导出备份）。
- 如需用自己的签名发布，设置环境变量 `ANDROID_KEYSTORE_PATH`、
  `ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`
  后再构建即可（见 `android/app/build.gradle`）。
- 注意：`android/app/src/main/kotlin/com/todays/app/MainActivity.kt` 必须继承
  `FlutterFragmentActivity`，否则指纹解锁无法调起；`proguard-rules.pro` 与
  `res/raw/keep.xml` 请勿删除，通知插件的保留规则在其中。

## 项目结构

```
lib/
├── main.dart                 # 入口
├── app.dart                  # MaterialApp、主题、启动门（协议/引导/锁屏）
├── core/                     # 主题、常量（心情配色、设置键）、工具
├── domain/                   # 实体与仓储接口
├── data/                     # Drift 数据库与仓储实现
├── application/              # Riverpod providers
├── infrastructure/           # 备份、日志、通知、应用锁、系统设置跳转
├── plugins/                  # JS 插件系统（runtime / api / manager）
├── presentation/             # 首页 / 编辑器 / 详情 / 统计 / 搜索 / 设置 /
│                             # 时光胶囊 / 锁屏 / 引导 / 协议
└── l10n/                     # 中英文文案（app_strings.dart）
test/                         # 单元与组件测试
docs/PLUGIN_API.md            # 插件 API 文档
assets/plugins/               # 内置示例插件
.github/workflows/            # CI：analyze + test + 构建 APK
```

## 插件系统

用户可导入自己编写的单个 `.js` 文件扩展功能。插件运行在独立的 QuickJS 运行时中，
与宿主隔离：不能直接访问数据库、文件系统或 Flutter 对象，只能调用受控 Host API，
每次调用都检查权限；异常与超时不会导致 App 崩溃。

- 插件格式、元信息头、权限列表与完整 API：见 [docs/PLUGIN_API.md](docs/PLUGIN_API.md)。
- 内置示例：`assets/plugins/MoodStatistics.js`（心情统计）。
- 插件联网权限默认关闭；开启后只能访问用户逐个批准的 https 域名，
  可用于接入用户自己的 AI 接口生成年度分析等报告，结果可保存为日记。

## 参与贡献

原作者不再持续维护，**这个项目靠社区活下去**。无论是修一个小 bug、补一条翻译，
还是实现一个新功能，都欢迎提交 Pull Request。

简要流程（详见 [CONTRIBUTING.md](CONTRIBUTING.md)）：

1. Fork 本仓库，从 `main` 切出功能分支（如 `fix/reminder-time`、`feat/widget`）。
2. 改动前先开 Issue 说明想做什么（小修小补可直接 PR）。
3. 本地跑通 `flutter analyze` 与 `flutter test`，新功能请补测试。
4. 提交信息建议用约定式格式：`fix: ...`、`feat: ...`、`docs: ...`、`refactor: ...`。
5. 发起 PR 到 `main`，说明改动内容与验证方式；CI 会自动跑 analyze、test 与 APK 构建。

报告问题时请使用仓库的 Issue 模板，附上版本、设备、复现步骤；
如能导出日志（设置 → 关于卡片连点 6 次），一并附上会更容易定位。

## 许可证

[MIT License](LICENSE) © 2026 Cr4sh / Todays contributors。

你可以自由使用、复制、修改与分发本项目代码，须保留版权与许可声明。
软件按「现状」提供，不附带任何担保。
