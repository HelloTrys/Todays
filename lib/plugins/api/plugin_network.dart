import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';

/// 插件受控联网（network 权限）。
///
/// 安全边界：
/// - 仅 https；禁止本机/内网/保留地址（字面 IP 与域名解析结果都查）；
/// - 域名白名单：首次访问某域名需用户弹窗确认，确认后存入插件专属
///   存储，之后同域名不再询问；用户可在插件详情里移除；
/// - 方法白名单、请求体与响应体大小上限、超时上限；
/// - 不跟随重定向（防重定向到内网）；
/// - 日志只记方法/域名/状态码/耗时，绝不记请求头、请求体与完整 URL，
///   API Key 不会进日志。
class PluginNetworkException implements Exception {
  PluginNetworkException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class PluginHttpRequest {
  PluginHttpRequest({
    required this.uri,
    required this.method,
    required this.headers,
    required this.bodyBytes,
    required this.timeout,
  });
  final Uri uri;
  final String method;
  final Map<String, String> headers;
  final List<int> bodyBytes;
  final Duration timeout;
}

class PluginHttpResponse {
  PluginHttpResponse({
    required this.status,
    required this.headers,
    required this.body,
  });
  final int status;
  final Map<String, String> headers;
  final String body;
}

typedef PluginHttpTransport = Future<PluginHttpResponse> Function(
    PluginHttpRequest request);

/// 首次访问域名时的用户确认回调。返回 true 才放行并加入白名单。
typedef PluginHostConfirm = Future<bool> Function(String host);

class PluginNetworkService {
  PluginNetworkService({
    required this.pluginId,
    required this.settingsRepository,
    this.confirmHost,
    PluginHttpTransport? transport,
    Future<List<InternetAddress>> Function(String host)? resolver,
    void Function(String message)? logger,
  })  : _transport = transport ?? _defaultTransport,
        _resolver = resolver ?? InternetAddress.lookup,
        _logger = logger ??
            ((m) => AppLogger.info('plugin_network', m));

  final String pluginId;
  final SettingsRepository settingsRepository;
  final PluginHostConfirm? confirmHost;
  final PluginHttpTransport _transport;
  final Future<List<InternetAddress>> Function(String host) _resolver;
  final void Function(String message) _logger;

  static const int maxRequestBytes = 512 * 1024;
  static const int maxResponseBytes = 1024 * 1024;
  static const Duration defaultTimeout = Duration(seconds: 30);
  static const Duration maxTimeout = Duration(seconds: 60);
  static const Set<String> allowedMethods = {
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
  };

  String get _hostsKey => 'plugin:$pluginId:networkHosts';

  Future<List<String>> allowedHosts() async {
    final raw = await settingsRepository.get(_hostsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => e.toString()).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> removeHost(String host) async {
    final hosts = await allowedHosts()..remove(host);
    await settingsRepository.set(_hostsKey, jsonEncode(hosts));
  }

  /// 校验 URL 并返回 Uri。非法抛 [PluginNetworkException]。
  static Uri validateUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) {
      throw PluginNetworkException('invalid_url', '插件网络请求地址无效');
    }
    if (uri.scheme != 'https') {
      throw PluginNetworkException('https_only', '插件网络请求仅支持 https');
    }
    if (uri.userInfo.isNotEmpty) {
      throw PluginNetworkException('invalid_url', '插件网络请求地址无效');
    }
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.local')) {
      throw PluginNetworkException('blocked_host', '禁止访问本机或内网地址');
    }
    final ip = InternetAddress.tryParse(host);
    if (ip != null && isBlockedAddress(ip)) {
      throw PluginNetworkException('blocked_host', '禁止访问本机或内网地址');
    }
    return uri;
  }

  /// 本机/内网/保留地址判定（IPv4 + IPv6）。
  static bool isBlockedAddress(InternetAddress ip) {
    if (ip.isLoopback || ip.isLinkLocal || ip.isMulticast) return true;
    final b = ip.rawAddress;
    if (ip.type == InternetAddressType.IPv4 && b.length == 4) {
      if (b[0] == 0 || b[0] == 10 || b[0] == 127) return true;
      if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
      if (b[0] == 192 && b[1] == 168) return true;
      if (b[0] == 169 && b[1] == 254) return true;
      if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true; // CGNAT
      if (b[0] >= 240) return true; // 保留段
      return false;
    }
    if (b.length == 16) {
      // ::1 回环、:: 未指定、fe80::/10 链路本地、fc00::/7 唯一本地
      if (b.every((x) => x == 0)) return true;
      if (b[15] == 1 && b.sublist(0, 15).every((x) => x == 0)) return true;
      if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return true;
      if ((b[0] & 0xfe) == 0xfc) return true;
      // IPv4 映射地址 ::ffff:a.b.c.d 按内嵌 IPv4 判定
      if (b.sublist(0, 10).every((x) => x == 0) &&
          b[10] == 0xff &&
          b[11] == 0xff) {
        return isBlockedAddress(
            InternetAddress.fromRawAddress(b.sublist(12)));
      }
    }
    return false;
  }

  Future<Map<String, dynamic>> request(Map<String, dynamic> args) async {
    final uri = validateUrl(args['url'] as String? ?? '');
    final method = (args['method'] as String? ?? 'GET').toUpperCase();
    if (!allowedMethods.contains(method)) {
      throw PluginNetworkException('bad_method', '不支持的请求方法：$method');
    }
    final headers = <String, String>{};
    final rawHeaders = args['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((k, v) => headers[k.toString()] = v.toString());
    }
    final rawBody = args['body'];
    final bodyText = rawBody == null
        ? ''
        : rawBody is String
            ? rawBody
            : jsonEncode(rawBody);
    final bodyBytes = utf8.encode(bodyText);
    if (bodyBytes.length > maxRequestBytes) {
      throw PluginNetworkException('body_too_large', '插件请求体过大');
    }
    var timeout = defaultTimeout;
    final timeoutMs = args['timeoutMs'];
    if (timeoutMs is num && timeoutMs > 0) {
      timeout = Duration(milliseconds: timeoutMs.toInt());
      if (timeout > maxTimeout) timeout = maxTimeout;
    }

    // 域名白名单：未确认过的域名先弹窗，用户拒绝直接拦截。
    final host = uri.host.toLowerCase();
    final hosts = await allowedHosts();
    if (!hosts.contains(host)) {
      // 确认弹窗无人处理不能无限挂起：60 秒未确认按拒绝处理。
      final confirmed = await (confirmHost?.call(host) ??
              Future.value(false))
          .timeout(const Duration(seconds: 60), onTimeout: () => false);
      if (!confirmed) {
        _logger('插件 $pluginId 访问未确认域名被拒绝：$host');
        throw PluginNetworkException(
            'host_not_allowed', '用户未允许插件访问域名：$host');
      }
      hosts.add(host);
      await settingsRepository.set(_hostsKey, jsonEncode(hosts));
    }

    // 域名解析结果也不能落到内网（防 DNS 指向本机）。
    if (InternetAddress.tryParse(host) == null) {
      // DNS 解析无超时会挂死整个插件运行：10 秒上限。
      final addresses = await _resolver(host)
          .timeout(const Duration(seconds: 10));
      if (addresses.isEmpty || addresses.any(isBlockedAddress)) {
        _logger('插件 $pluginId 域名解析到内网被拦截：$host');
        throw PluginNetworkException('blocked_host', '禁止访问本机或内网地址');
      }
    }

    final started = DateTime.now();
    try {
      final response = await _transport(PluginHttpRequest(
        uri: uri,
        method: method,
        headers: headers,
        bodyBytes: bodyBytes,
        timeout: timeout,
      )).timeout(timeout);
      _logger('插件 $pluginId $method $host -> ${response.status} '
          '(${DateTime.now().difference(started).inMilliseconds}ms)');
      return {
        'status': response.status,
        'ok': response.status >= 200 && response.status < 300,
        'headers': response.headers,
        'body': response.body,
      };
    } on TimeoutException {
      _logger('插件 $pluginId $method $host 超时');
      throw PluginNetworkException('timeout', '插件网络请求超时');
    } on PluginNetworkException {
      rethrow;
    } catch (e) {
      _logger('插件 $pluginId $method $host 失败');
      throw PluginNetworkException('network_error', '插件网络请求失败');
    }
  }

  static Future<PluginHttpResponse> _defaultTransport(
      PluginHttpRequest request) async {
    final client = HttpClient()..connectionTimeout = request.timeout;
    try {
      final req = await client.openUrl(request.method, request.uri);
      req.followRedirects = false;
      request.headers.forEach((k, v) => req.headers.set(k, v));
      if (request.bodyBytes.isNotEmpty) req.add(request.bodyBytes);
      final resp = await req.close();
      final bytes = <int>[];
      await for (final chunk in resp) {
        bytes.addAll(chunk);
        if (bytes.length > maxResponseBytes) {
          throw PluginNetworkException('response_too_large', '插件响应过大');
        }
      }
      final headers = <String, String>{};
      resp.headers.forEach((name, values) {
        headers[name] = values.join(', ');
      });
      return PluginHttpResponse(
        status: resp.statusCode,
        headers: headers,
        body: utf8.decode(bytes, allowMalformed: true),
      );
    } finally {
      client.close(force: true);
    }
  }
}
