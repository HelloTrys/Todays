import 'dart:async';
import 'dart:convert';

import 'package:flutter_js/flutter_js.dart';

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

  /// 注册宿主消息通道：JS 通过 sendMessage(channel, payload) 调用宿主。
  void onMessage(String channel, Future<String?> Function(String payload) handler);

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

  @override
  Future<dynamic> evaluate(String code, {Duration timeout = const Duration(seconds: 10)}) async {
    if (_disposed) throw PluginException('运行时已释放');
    try {
      final result = await Future(() => _runtime.evaluate(code)).timeout(timeout);
      return _decode(result);
    } on TimeoutException {
      throw PluginTimeoutException();
    } catch (e) {
      throw PluginException(e.toString());
    }
  }

  /// flutter_js 返回的是 JS 值的字符串表示；约定插件返回 JSON 字符串。
  dynamic _decode(dynamic result) {
    if (result is String) {
      final trimmed = result.trim();
      if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
          (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
        try {
          return jsonDecode(trimmed);
        } catch (_) {
          return result;
        }
      }
      return result;
    }
    return result;
  }

  @override
  void onMessage(String channel, Future<String?> Function(String payload) handler) {
    _runtime.onMessage(channel, (dynamic args) async {
      final payload = args?.toString() ?? '';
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
