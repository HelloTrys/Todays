# 贡献指南

感谢你愿意维护 Todays。原作者已不再持续维护，本项目完全靠社区贡献延续：
修 bug、加功能、补翻译、改文档、写插件，都非常欢迎。

## 开始之前

- 环境：Flutter **3.24.5**（stable）/ Dart 3.5、JDK **17**（与 CI 一致）。
- 先跑一遍基线，确认本地环境没问题：

  ```bash
  flutter pub get
  flutter analyze   # 应为 No issues found
  flutter test      # 应全部通过
  ```

- 大改动（新功能、架构调整、UI 重做）请先开 Issue 讨论方向，避免白写；
  小修小补（错别字、明显 bug、文档）可以直接发 PR。

## 报告问题（Issue）

请使用仓库的 Issue 模板，尽量包含：

- Todays 版本（设置 → 关于）、Android 版本与设备型号；
- 复现步骤、期望结果、实际结果；
- 如可复现崩溃或异常，附上导出的日志：
  设置页关于卡片（Todays 行）连续点 6 次即可导出日志文件。
  **发日志前请自行检查其中不含你的日记内容或密钥。**

## 提交代码（Pull Request）

1. Fork 本仓库，从 `main` 切分支：`fix/<简述>`、`feat/<简述>`、`docs/<简述>`。
2. 一个 PR 只做一件事；改动尽量小而聚焦，不要顺手重构无关代码。
3. 代码风格与现有代码保持一致：
   - 提交前运行 `dart format lib test`；
   - `flutter analyze` 必须零问题（CI 会检查）；
   - 注释用中文，说明「为什么」而不只是「做什么」，与现有注释风格一致；
   - UI 保持现有风格：实色卡片、毛玻璃只用于导航层（导航栏/悬浮按钮/底部弹层），
     滚动列表不要用毛玻璃。
4. 新功能或 bug 修复请补测试（`test/` 下已有大量示例可参考）；
   改了行为就同步改对应测试，不要删测试来让 CI 变绿。
5. 提交信息建议用约定式格式，一行说清：

   ```
   fix: 提醒时间跨午夜时排程错误
   feat: 首页增加往年今日卡片
   docs: 补充插件联网权限说明
   refactor: 抽取日记卡片公共组件
   ```

6. PR 描述写清：改了什么、为什么、如何验证（跑了哪些测试/真机验证了什么）。
   CI 会自动运行 analyze、test 并构建 APK，全部通过后再合并。

## 注意事项（踩过的坑）

- `MainActivity` 必须继承 `FlutterFragmentActivity`，否则指纹解锁调不起来。
- 不要删除 `android/app/proguard-rules.pro` 与 `res/raw/keep.xml`：
  通知插件的 Gson 保留规则在其中，缺了 release 包排程会崩。
- 发布版本号在三处同步：`pubspec.yaml` 的 `version`、设置页关于的硬编码版本。
- 不要把 keystore、密码、token、API key 提交进仓库；
  签名只通过环境变量注入（见 README「本地构建」）。
- 插件系统是安全边界：新增 Host API 必须走权限检查，
  联网只允许用户逐个批准的 https 域名，禁止访问本机/内网地址。

## 翻译与文档

- 文案集中在 `lib/l10n/app_strings.dart`（中文 + English 两套），新增文案两套都要补。
- 文档在 `docs/`，插件相关改动请同步更新 `docs/PLUGIN_API.md`。

## 行为准则

友善、就事论事。维护者有权关闭与项目无关、重复或无复现信息的 Issue。
