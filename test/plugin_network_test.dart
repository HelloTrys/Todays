import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/plugins/api/permissions.dart';
import 'package:todays/plugins/api/plugin_api.dart';
import 'package:todays/plugins/api/plugin_network.dart';

class _MemorySettings implements SettingsRepository {
  final Map<String, String> map = {};
  @override
  Future<String?> get(String key) async => map[key];
  @override
  Future<void> set(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
}

PluginNetworkService _service(
  _MemorySettings settings, {
  PluginHostConfirm? confirm,
  PluginHttpTransport? transport,
  List<String>? logs,
}) {
  return PluginNetworkService(
    pluginId: 'test-plugin',
    settingsRepository: settings,
    confirmHost: confirm,
    transport: transport ??
        (req) async => PluginHttpResponse(
            status: 200, headers: const {}, body: '{"ok":true}'),
    resolver: (host) async => [InternetAddress('93.184.216.34')],
    logger: (m) => logs?.add(m),
  );
}

void main() {
  group('插件联网权限', () {
    test('未授权 network 调用直接拒绝', () async {
      final api = TodaysPluginApi(
        pluginId: 'p',
        grantedPermissions: const {},
        diaryRepository: _UnusedDiary(),
        moodRepository: _UnusedMood(),
        settingsRepository: _MemorySettings(),
        networkService: _service(_MemorySettings(), confirm: (_) async => true),
      );
      expect(
        () => api.dispatch('network.request', {'url': 'https://example.com'}),
        throwsA(isA<PluginPermissionDenied>()),
      );
    });

    test('域名未确认被拒绝，确认后加入白名单不再询问', () async {
      final settings = _MemorySettings();
      var asks = 0;
      final denied = _service(settings, confirm: (_) async {
        asks++;
        return false;
      });
      expect(
        () => denied.request({'url': 'https://api.example.com/v1'}),
        throwsA(predicate(
            (e) => e is PluginNetworkException && e.code == 'host_not_allowed')),
      );

      final allowed = _service(settings, confirm: (_) async {
        asks++;
        return true;
      });
      final r = await allowed.request({'url': 'https://api.example.com/v1'});
      expect(r['status'], 200);
      expect(await allowed.allowedHosts(), ['api.example.com']);
      final asksAfterAllow = asks;
      await allowed.request({'url': 'https://api.example.com/v2'});
      expect(asks, asksAfterAllow, reason: '白名单内域名不再弹窗');
    });

    test('仅 https，http 被拒绝', () async {
      final s = _service(_MemorySettings(), confirm: (_) async => true);
      expect(
        () => s.request({'url': 'http://example.com'}),
        throwsA(predicate(
            (e) => e is PluginNetworkException && e.code == 'https_only')),
      );
    });

    test('内网/本机地址拦截（字面与解析结果）', () async {
      final s = _service(_MemorySettings(), confirm: (_) async => true);
      for (final url in [
        'https://127.0.0.1/x',
        'https://192.168.1.1/x',
        'https://10.0.0.5/x',
        'https://172.16.0.1/x',
        'https://[::1]/x',
        'https://localhost/x',
      ]) {
        expect(
          () => s.request({'url': url}),
          throwsA(predicate((e) =>
              e is PluginNetworkException && e.code == 'blocked_host')),
          reason: url,
        );
      }
      // 域名解析到内网也拦截
      final rebinding = PluginNetworkService(
        pluginId: 'p',
        settingsRepository: _MemorySettings(),
        confirmHost: (_) async => true,
        transport: (req) async =>
            PluginHttpResponse(status: 200, headers: const {}, body: ''),
        resolver: (_) async => [InternetAddress('192.168.0.9')],
        logger: (_) {},
      );
      expect(
        () => rebinding.request({'url': 'https://evil.example.com'}),
        throwsA(predicate(
            (e) => e is PluginNetworkException && e.code == 'blocked_host')),
      );
    });

    test('超时抛 timeout', () async {
      final s = _service(
        _MemorySettings(),
        confirm: (_) async => true,
        transport: (req) =>
            Future.delayed(const Duration(seconds: 5),
                () => PluginHttpResponse(status: 200, headers: const {}, body: '')),
      );
      expect(
        () => s.request({'url': 'https://api.example.com', 'timeoutMs': 50}),
        throwsA(predicate(
            (e) => e is PluginNetworkException && e.code == 'timeout')),
      );
    });

    test('日志不含 API Key 与请求体', () async {
      final logs = <String>[];
      final s = _service(_MemorySettings(),
          confirm: (_) async => true, logs: logs);
      await s.request({
        'url': 'https://api.example.com/v1/chat',
        'method': 'POST',
        'headers': {'Authorization': 'Bearer secret-key-123'},
        'body': '{"prompt":"private diary"}',
      });
      final joined = logs.join('\n');
      expect(joined.contains('secret-key-123'), isFalse);
      expect(joined.contains('private diary'), isFalse);
      expect(joined.contains('api.example.com'), isTrue);
    });

    test('network 权限 id 可解析', () {
      expect(PluginPermission.byId('network'), PluginPermission.network);
    });
  });
}

class _UnusedDiary implements DiaryRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _UnusedMood implements MoodRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
