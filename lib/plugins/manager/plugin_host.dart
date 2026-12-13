import 'dart:async';
import 'dart:convert';

import 'dart:io';

import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/plugins/api/permissions.dart';
import 'package:todays/plugins/api/plugin_api.dart';
import 'package:todays/plugins/api/plugin_network.dart';
import 'package:todays/plugins/manager/plugin_manager.dart';
import 'package:todays/plugins/runtime/plugin_bridge_codec.dart';
import 'package:todays/plugins/runtime/runtime_adapter.dart';

/// 插件宿主：为单个插件创建隔离运行时、注入 Todays API、执行并捕获异常。
///
/// 插件调用宿主的机制（flutter_js 消息通道）：
/// - 注入的 prelude 在 JS 全局定义 `Todays` 对象，各方法返回 Promise；
/// - JS 调用 `Todays.<method>(args)` 时，prelude 用
///   `sendMessage('todays', JSON)` 把请求发给 Dart；
/// - Dart 在通道回调里按权限分发给 [TodaysPluginApi]，再用
///   `__todaysResolve(id, resultJson)` 把结果回填给 JS；
/// - 插件入口约定：定义 `async function main()`，宿主执行它并取返回值。
/// - 插件异常、超时只记录到运行日志，不会让 App 崩溃。
class PluginHost {
  PluginHost({
    required this.plugin,
    required this.grantedPermissions,
    required this.diaryRepository,
    required this.moodRepository,
    required this.settingsRepository,
    this.manager,
    JsRuntimeAdapter Function()? runtimeFactory,
    this.confirmNetworkHost,
    this.sourceLoader,
    this.networkTransport,
    this.networkResolver,
  }) : _runtimeFactory = runtimeFactory ?? (() => FlutterJsRuntimeAdapter());

  final PluginInfo plugin;
  final Set<PluginPermission> grantedPermissions;
  final DiaryRepository diaryRepository;
  final MoodRepository moodRepository;
  final SettingsRepository settingsRepository;
  final PluginManager? manager;
  final JsRuntimeAdapter Function() _runtimeFactory;

  /// 插件首次访问某域名时的用户确认（管理页弹窗注入）。
  final PluginHostConfirm? confirmNetworkHost;

  /// 插件源码读取（测试注入；为空时经 [manager] 读文件）。
  final Future<String> Function(String entryPath)? sourceLoader;

  /// 联网传输与域名解析（测试注入 mock fetch；为空时走真实网络）。
  final PluginHttpTransport? networkTransport;
  final Future<List<InternetAddress>> Function(String host)? networkResolver;

  final List<String> log = [];

  static const String _prelude = '''
var __todaysSeq = 0;
var __todaysPending = {};
var __todaysResult = null;
var __todaysError = null;
function __todaysResolve(id, resultJson) {
  var entry = __todaysPending[id];
  if (entry) { delete __todaysPending[id]; entry.resolve(JSON.parse(resultJson)); }
}
function __todaysReject(id, message) {
  var entry = __todaysPending[id];
  if (entry) { delete __todaysPending[id]; entry.reject(new Error(message)); }
}
function __todaysCall(method, args) {
  return new Promise(function (resolve, reject) {
    var id = 'c' + (++__todaysSeq);
    __todaysPending[id] = { resolve: resolve, reject: reject };
    sendMessage('todays', JSON.stringify({ id: id, method: method, args: args || {} }));
  });
}
var Todays = {
  getDiaries: function (args) { return __todaysCall('diary.get', args); },
  searchDiaries: function (keyword) { return __todaysCall('diary.search', { keyword: keyword }); },
  getDiaryCount: function () { return __todaysCall('diary.count', {}); },
  createDiary: function (args) { return __todaysCall('diary.create', args); },
  getMoods: function (args) { return __todaysCall('mood.get', args); },
  getMoodTypes: function () { return __todaysCall('mood.types', {}); },
  setMood: function (args) { return __todaysCall('mood.set', args); },
  storageGet: function (key) { return __todaysCall('storage.get', { key: key }); },
  storageSet: function (key, value) { return __todaysCall('storage.set', { key: key, value: value }); },
  httpRequest: function (args) { return __todaysCall('network.request', args); },
  fetch: function (url, options) {
    options = options || {};
    return __todaysCall('network.request', {
      url: url,
      method: options.method || 'GET',
      headers: options.headers || {},
      body: options.body == null ? null : options.body,
      timeoutMs: options.timeoutMs || null
    }).then(function (r) {
      return {
        status: r.status,
        ok: r.ok,
        headers: r.headers,
        text: function () { return Promise.resolve(r.body); },
        json: function () { return Promise.resolve(JSON.parse(r.body)); }
      };
    });
  }
};
var fetch = Todays.fetch;
''';

  /// 运行插件：返回 main() 的返回值（JSON 可序列化），失败返回 null 并记日志。
  Future<dynamic> run() async {
    final api = TodaysPluginApi(
      pluginId: plugin.id,
      grantedPermissions: grantedPermissions,
      diaryRepository: diaryRepository,
      moodRepository: moodRepository,
      settingsRepository: settingsRepository,
      networkService: PluginNetworkService(
        pluginId: plugin.id,
        settingsRepository: settingsRepository,
        confirmHost: confirmNetworkHost,
        transport: networkTransport,
        resolver: networkResolver,
      ),
    );
    final runtime = _runtimeFactory();
    runtime.onMessage('todays', (payload) async {
      String? id;
      try {
        // payload 已由适配层归一化为 JSON 字符串；这里再容错接受
        // 已解码的 Map，避免任一引擎通道形态变化时再次断桥。
        final request = decodePluginRequest(payload);
        id = request['id']?.toString();
        final method = request['method']?.toString() ?? '';
        final rawArgs = request['args'];
        final args = rawArgs is Map
            ? rawArgs.map((k, v) => MapEntry(k.toString(), v))
            : <String, dynamic>{};
        final result = await api.dispatch(method, args);
        if (id != null) {
          unawaited(runtime.evaluate(
            '__todaysResolve(${jsonEncode(id)}, '
            '${jsonEncode(jsonEncode(result))})',
          ));
        }
      } catch (e) {
        if (id != null) {
          try {
            unawaited(runtime.evaluate(
              '__todaysReject(${jsonEncode(id)}, ${jsonEncode(e.toString())})',
            ));
          } catch (_) {
            // 回填失败也只记日志，不崩溃。
          }
        }
        log.add(AppStrings.current.pluginApiFailed(e));
      }
      return null;
    });
    try {
      final source =
          await (sourceLoader ?? manager!.readSource)(plugin.entryPath);
      await runtime.evaluate(_prelude);
      await runtime.evaluate(source);
      // 插件入口约定为 async function main()。QuickJS 的 evaluate 是同步的，
      // 因此让 main() 把结果写进全局 __todaysResult，宿主轮询读取。
      await runtime.evaluate(
        'main().then(function (r) { __todaysResult = JSON.stringify(r); })'
        '.catch(function (e) { __todaysError = String(e && e.message || e); });',
      );
      // 联网插件（如 AI 分析）单次请求最长 60 秒，运行上限放宽到 90 秒。
      final deadline = DateTime.now().add(Duration(
          seconds:
              grantedPermissions.contains(PluginPermission.network) ? 90 : 15));
      while (DateTime.now().isBefore(deadline)) {
        final error = await runtime.evaluate('__todaysError');
        if (error != null && error.toString().isNotEmpty) {
          throw PluginException(error.toString());
        }
        final result = await runtime.evaluate('__todaysResult');
        if (result != null && !(result is String && result.isEmpty)) {
          log.add(AppStrings.current.pluginRunLogDone);
          // 适配层已把 JSON 字符串解码为 Map/List；若仍是字符串再解一次。
          return result is String ? jsonDecode(result) : result;
        }
        await Future.delayed(const Duration(milliseconds: 200));
      }
      throw PluginTimeoutException();
    } on PluginException catch (e) {
      log.add(AppStrings.current.pluginRunLogError(e));
      return null;
    } catch (e) {
      log.add(AppStrings.current.pluginRunLogError(e));
      return null;
    } finally {
      runtime.dispose();
    }
  }
}
