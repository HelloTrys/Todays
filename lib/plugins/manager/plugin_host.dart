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
    this.onProgress,
    this.runTimeoutOverride,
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

  /// 每步进度回调（管理页即时写 AppLogger，挂死也能定位卡在哪一步）。
  final void Function(String message)? onProgress;

  /// 运行上限覆盖（测试注入短超时；为空按权限取 90/15 秒）。
  final Duration? runTimeoutOverride;

  final List<String> log = [];
  bool _cancelled = false;

  /// 取消本次运行：轮询立即退出并释放运行时。
  void cancel() => _cancelled = true;

  Duration get _runLimit =>
      runTimeoutOverride ??
      Duration(
          seconds:
              grantedPermissions.contains(PluginPermission.network) ? 90 : 15);

  void _progress(String message) {
    log.add(message);
    onProgress?.call(message);
  }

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
        _progress('Host API $method 开始');
        final sw = Stopwatch()..start();
        final result = await api.dispatch(method, args);
        _progress('Host API $method 完成（${sw.elapsedMilliseconds}ms）');
        if (id != null && !_cancelled) {
          await runtime.evaluate(
            '__todaysResolve(${jsonEncode(id)}, '
            '${jsonEncode(jsonEncode(result))})',
          );
        }
      } catch (e) {
        _progress('Host API 调用失败：$e');
        if (id != null && !_cancelled) {
          try {
            await runtime.evaluate(
              '__todaysReject(${jsonEncode(id)}, ${jsonEncode(e.toString())})',
            );
          } catch (_) {
            // 回填失败也只记日志，不崩溃。
          }
        }
        log.add(AppStrings.current.pluginApiFailed(e));
      }
      return null;
    });
    try {
      // 硬超时兜底：即使轮询 evaluate 本身挂起，run() 也必在
      // 上限+5 秒内返回，绝不无限转圈。
      return await _execute(runtime, api).timeout(
        _runLimit + const Duration(seconds: 5),
        onTimeout: () {
          _progress('插件运行硬超时（${_runLimit.inSeconds} 秒），已强制结束');
          log.add(
              AppStrings.current.pluginRunLogError(PluginTimeoutException()));
          return null;
        },
      );
    } finally {
      runtime.dispose();
    }
  }

  Future<dynamic> _execute(
      JsRuntimeAdapter runtime, TodaysPluginApi api) async {
    try {
      final source =
          await (sourceLoader ?? manager!.readSource)(plugin.entryPath);
      _progress('插件源码已载入（${source.length} 字符）');
      await runtime.evaluate(_prelude);
      await runtime.evaluate(source);
      // 插件入口约定为 async function main()。QuickJS 的 evaluate 是同步的，
      // 因此让 main() 把结果写进全局 __todaysResult，宿主轮询读取；
      // 每轮必须泵送 Promise 微任务，否则 await 续体永不运行。
      await runtime.evaluate(
        'main().then(function (r) { __todaysResult = JSON.stringify(r); })'
        '.catch(function (e) { __todaysError = String(e && e.message || e); });',
      );
      _progress('main() 已启动，等待结果（上限 ${_runLimit.inSeconds} 秒）');
      final sw = Stopwatch()..start();
      var lastBeat = 0;
      while (sw.elapsed < _runLimit) {
        if (_cancelled) throw PluginException('插件运行已取消');
        runtime.pumpPendingJobs();
        final error = await runtime.evaluate('__todaysError');
        if (error != null && error.toString().isNotEmpty) {
          throw PluginException(error.toString());
        }
        final result = await runtime.evaluate('__todaysResult');
        if (result != null && !(result is String && result.isEmpty)) {
          _progress('插件运行完成（${sw.elapsedMilliseconds}ms）');
          log.add(AppStrings.current.pluginRunLogDone);
          // 适配层已把 JSON 字符串解码为 Map/List；若仍是字符串再解一次。
          return result is String ? jsonDecode(result) : result;
        }
        final sec = sw.elapsed.inSeconds;
        if (sec >= lastBeat + 10) {
          lastBeat = sec;
          _progress('插件仍在运行（已 $sec 秒）');
        }
        await Future.delayed(const Duration(milliseconds: 200));
      }
      _progress('插件运行超时（${_runLimit.inSeconds} 秒）');
      throw PluginTimeoutException();
    } on PluginException catch (e) {
      log.add(AppStrings.current.pluginRunLogError(e));
      return null;
    } catch (e) {
      log.add(AppStrings.current.pluginRunLogError(e));
      return null;
    }
  }
}
