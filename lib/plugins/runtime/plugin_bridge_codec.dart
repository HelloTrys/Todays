import 'dart:convert';

/// 插件桥接编解码（纯 Dart，可单测）。
///
/// 背景：flutter_js 的 QuickJS 通道在把 JS `sendMessage(channel, json)`
/// 交给 Dart 回调前，已经先 `jsonDecode(message)` 了一次，回调拿到的
/// 是解码后的 Map/List，而不是 JSON 字符串。旧代码对回调参数直接
/// `toString()`，得到 Dart Map 字面量
/// `{id: c1, method: storage.get, args: {key: aiConfig}}`（键和值都
/// 没有引号），再 `jsonDecode` 必然抛 FormatException，插件的第一次
/// Host API 调用就失败、Promise 永不 resolve，最终执行超时。
///
/// 这里统一归一化两种形态：字符串原样透传（JavaScriptCore 通道），
/// 已解码的 Map/List/标量重新 jsonEncode（QuickJS 通道）。
String normalizePluginMessagePayload(dynamic args) {
  if (args == null) return '';
  if (args is String) return args;
  return jsonEncode(args);
}

/// 解析插件发给宿主的请求 `{id, method, args}`。
///
/// [payload] 可以是 JSON 字符串，也可以是已被引擎解码的 Map，
/// 两种形态都接受，避免任一通道实现变化时再次断桥。
Map<String, dynamic> decodePluginRequest(dynamic payload) {
  final dynamic decoded = payload is String ? jsonDecode(payload) : payload;
  if (decoded is Map) {
    return decoded.map((k, v) => MapEntry(k.toString(), v));
  }
  throw FormatException('插件请求格式无效：$payload');
}

/// 把 JS evaluate 的返回值归一化为 Dart 值。
///
/// flutter_js 的 evaluate 返回 JsEvalResult（stringResult + rawResult），
/// 不是字符串本身；旧代码拿对象和 String 比较永远不成立，宿主轮询
/// `__todaysResult` / `__todaysError` 永远读不到结果，只能超时。
/// 适配层负责先取 rawResult，这里再处理 rawResult 的形态：
/// - JS 对象/数组已被引擎转成 Map/List，原样返回；
/// - JS 字符串若是 JSON 对象/数组文本（插件约定 JSON.stringify 回传），
///   解码为 Map/List；
/// - 其余字符串、数字、布尔、null 原样返回。
dynamic decodePluginEvalValue(dynamic value) {
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed == 'null' || trimmed == 'undefined') return null;
    if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
        (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
      try {
        return jsonDecode(trimmed);
      } catch (_) {
        return value;
      }
    }
    return value;
  }
  return value;
}
