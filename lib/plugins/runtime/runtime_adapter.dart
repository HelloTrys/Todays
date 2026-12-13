import 'dart:async';

import 'package:flutter_js/flutter_js.dart';
import 'package:todays/plugins/runtime/plugin_bridge_codec.dart';

/// JS 运行时适配层（Runtime Adapter）。
///
/// 目的：把业务代码与具体 JS 引擎解耦。当前实现基于 flutter_js（QuickJS），
/// 如需更换引擎，只需实现 [JsRuntimeAdapter]，宿主代码不用改。
///
/// 安全要点（需求文档 §八）：
/// - 每个插件独占一个运行时实例，插件之间相互隔离；
/// - 插件不能直接操作 Flutter 对象、不能直接访问 SQLite、不能执行 Dart 代码；
/// - 所有能力只通过受控的 Host API（见 plugin_api.dart）暴露；
/// - 执行有超时限制，异常被捕获，不会导致 App 崩溃；
/// - 不要把 JS eval 或简单字符串过滤当成沙箱：隔离由独立运行时 + 受控 API 保证。
abstract class JsRuntimeAdapter {
  /// 执行一段 JS，返回 JSON 可序列化结果。超时抛 [PluginTimeoutException]。
  Future<dynamic> evaluate(String code, {Duration timeout});

  /// 泵送 QuickJS Promise 微任务队列。
  ///
  /// QuickJS 的 JS_Eval 不会自动执行 pending jobs：Promise 的
  /// then/await 续体只排队不运行。宿主回填 __todaysResolve 后
  /// 必须泵送，否则插件 main() 永远卡在第一次 await（真机挂死
  /// 根因：evaluate 轮询 __todaysResult 也不泵送）。
  void pumpPendingJobs();

  /// 注册宿主消息通道：JS 通过 sendMessage(channel, payload) 调用宿主。
  void onMessage(
      String channel, Future<String?> Function(String payload) handler);

  /// 释放运行时。
  void dispose();
}

class PluginException implements Exception {
  PluginException(this.message);
  final String message;
  @override
  String toString() => 'PluginException: $message';
}

class PluginTimeoutException extends PluginException {
  PluginTimeoutException() : super('插件执行超时');
}

class FlutterJsRuntimeAdapter implements JsRuntimeAdapter {
  FlutterJsRuntimeAdapter() : _runtime = getJavascriptRuntime();

  final JavascriptRuntime _runtime;
  bool _disposed = false;
  bool _pumping = false;

  @override
  Future<dynamic> evaluate(String code,
      {Duration timeout = const Duration(seconds: 10)}) async {
    if (_disposed) throw PluginException('运行时已释放');
    try {
      final result =
          await Future(() => _runtime.evaluate(code)).timeout(timeout);
      // eval 后立即泵送微任务，让 Promise 续体（await 之后的代码）
      // 真正运行；重入时跳过，由最外层泵送统一处理。
      pumpPendingJobs();
      return _decode(result);
    } on TimeoutException {
      throw PluginTimeoutException();
    } on PluginException {
      rethrow;
    } catch (e) {
      throw PluginException(e.toString());
    }
  }

  @override
  void pumpPendingJobs() {
    if (_disposed || _pumping) return;
    _pumping = true;
    try {
      _runtime.executePendingJob();
    } catch (_) {
      // 泵送异常只影响本次续体，宿主硬超时兜底，不崩溃。
    } finally {
      _pumping = false;
    }
  }

  /// flutter_js 的 evaluate 返回 JsEvalResult 对象（stringResult +
  /// rawResult），不是 JS 值本身。取 rawResult 再归一化：JS 对象已是
  /// Map/List，JSON 字符串解码为 Map/List，其余原样返回。
  /// JS 抛错时 isError 为 true，转成 PluginException 让宿主记日志。
  dynamic _decode(dynamic result) {
    if (result is JsEvalResult) {
      if (result.isError) {
        throw PluginException(result.stringResult);
      }
      return decodePluginEvalValue(result.rawResult);
    }
    return decodePluginEvalValue(result);
  }

  @override
  void onMessage(
      String channel, Future<String?> Function(String payload) handler) {
    _runtime.onMessage(channel, (dynamic args) async {
      // QuickJS 通道已把 JS 发来的 JSON 解码成 Map/List 再回调，
      // JavaScriptCore 通道则给原始字符串；统一归一化为 JSON 字符串，
      // 绝不能对 Map 直接 toString()（那是无引号的 Dart 字面量，
      // jsonDecode 必抛 FormatException）。
      final payload = normalizePluginMessagePayload(args);
      final response = await handler(payload);
      return response;
    });
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _runtime.dispose();
  }
}
