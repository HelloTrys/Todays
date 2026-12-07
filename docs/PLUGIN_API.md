# Todays 插件 API 文档

> 版本：0.1.0（随 Todays 第一版）
> 适用：为 Todays 编写 JavaScript 插件的开发者。

## 1. 插件是什么

Todays 允许用户导入自己编写的 `.js` 文件来扩展功能。插件运行在独立的
JavaScript 运行时（QuickJS，通过 `flutter_js`）中，与宿主隔离：

- 插件不能直接访问 SQLite 数据库、Flutter 内部对象或 Dart 代码；
- 插件不能直接读写文件系统、访问网络；
- 插件只能调用本文档列出的受控 Host API；
- 每次调用都会检查权限；未授权的调用会被拒绝；
- 插件异常、超时不会导致 App 崩溃。

## 2. 插件文件格式

单个 `.js` 文件。文件头必须用注释写明元信息：

```js
// @id mood-statistics
// @name 心情统计
// @version 1.0.0
// @author Todays
// @description 统计每种心情的出现次数与占比
// @permissions mood.read
```

| 字段 | 必填 | 说明 |
|---|---|---|
| `id` | 是 | 插件唯一 ID，只允许小写字母、数字、`-`、`_` |
| `name` | 是 | 显示名称 |
| `version` | 是 | 版本号，如 `1.0.0` |
| `author` | 否 | 作者 |
| `description` | 否 | 功能描述 |
| `permissions` | 否 | 申请的权限，逗号分隔，见 §5 |

入口约定：插件必须定义 `async function main()`，返回 JSON 可序列化结果
（对象、数组、字符串、数字）。宿主执行 `main()` 并展示返回结果。

源码检查：包含 `eval(`、`Function(`、`require(`、`import(` 的源码会被拒绝安装。
这只是第一道检查，真正的隔离由独立运行时 + 受控 API 保证。

> 未实现：`.zip` 插件包（`manifest.json` + `index.js` + `assets/`）。

## 3. 全局对象 `Todays`

宿主在运行插件前注入全局对象 `Todays`，所有方法返回 Promise。

### 日记 API

```js
// 按日期范围取日记（参数均为可选的 ISO 日期字符串）
await Todays.getDiaries({ start: '2026-01-01', end: '2026-12-31' });
// 返回：[{ id, title, content, entryDate, tags }]

// 按关键词搜索日记（标题/正文）
await Todays.searchDiaries('旅行');
// 返回：[{ id, title, content, entryDate, tags }]

// 日记总数
await Todays.getDiaryCount(); // 返回：数字

// 创建日记（经宿主业务层写入）
await Todays.createDiary({
  title: '标题',
  content: '正文',
  entryDate: '2026-12-06',   // 可选，默认今天
  tags: ['生活'],             // 可选
});
// 返回：新日记 id
```

### 心情 API

```js
// 按日期范围取心情
await Todays.getMoods({ start: '2026-01-01', end: '2026-12-31' });
// 返回：[{ date, moodTypeId, note }]

// 全部心情类型（预设 + 自定义）
await Todays.getMoodTypes();
// 返回：[{ id, name, colorValue, isCustom }]

// 修改某日心情
await Todays.setMood({ date: '2026-12-06', moodTypeId: 'happy', note: '' });
```

### 插件专属存储 API

```js
// 每个插件只能访问自己的键值空间，与其他插件隔离
await Todays.storageSet('lastRun', new Date().toISOString());
await Todays.storageGet('lastRun');
```

### 暂未开放

UI 注册（首页小组件/工具入口/插件页面/统计组件）、通知创建：
API 已预留权限位（`ui.widgets`、`notifications`），宿主实现后
在新版本文档中补充。不要尝试用其他方式操作界面或发通知。

## 4. 权限

| 权限 id | 名称 | 说明 |
|---|---|---|
| `diary.read` | 读取日记 | 读取日记内容 |
| `diary.create` | 创建日记 | 为用户创建日记 |
| `diary.update` | 修改日记 | 修改用户日记 |
| `diary.delete` | 删除日记 | 请求删除日记，每次删除都需用户二次确认 |
| `mood.read` | 读取心情 | 读取心情记录 |
| `mood.write` | 修改心情 | 修改每日心情 |
| `ui.widgets` | 界面扩展 | 在首页注册小组件与工具入口（预留） |
| `notifications` | 本地提醒 | 为用户创建本地提醒（预留） |
| `storage` | 插件存储 | 保存插件自己的数据 |

权限遵循最小权限原则：安装时向用户展示申请，用户可取消勾选；
安装后可在「插件详情」里随时撤销；卸载插件会清理其专属存储数据。

## 5. 示例插件

项目自带示例插件 `assets/plugins/MoodStatistics.js`：

- 只申请 `mood.read` 权限；
- 读取全部心情数据，统计每种心情的出现次数与占比；
- 返回 `{ title, totalDays, topMood, topCount, rows }`。

可在「设置 → 插件管理」中导入该文件（从项目目录复制到手机后选择），
点运行即可看到统计结果。

## 6. 错误处理

- 未授权的 API 调用：Promise reject，错误信息为 `插件未获得权限：<权限名>`；
- 未知的 API 方法：reject `未知的插件 API：<方法名>`；
- 执行超过 15 秒：宿主终止并记入运行日志；
- 插件抛错：宿主捕获并记入运行日志，App 不会崩溃，日记数据不受影响。

运行日志可在「插件管理 → 插件详情」中查看。
