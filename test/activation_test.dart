import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/subscription/activation.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';

class _FakeSettings implements SettingsRepository {
  _FakeSettings([Map<String, String>? seed]) : store = {...?seed};
  final Map<String, String> store;
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}

class _FakeStore implements SubscriptionStore {
  final controller = StreamController<List<StorePurchase>>.broadcast();
  @override
  Future<bool> isAvailable() async => false;
  @override
  Future<List<StoreProduct>> queryProducts() async => const [];
  @override
  Stream<List<StorePurchase>> get purchaseStream => controller.stream;
  @override
  Future<bool> buy(StoreProduct product) async => false;
  @override
  Future<void> restore() async {}
  @override
  Future<void> complete(StorePurchase purchase) async {}
}

/// 激活码接口替身，不真联网。
class _FakeActivationApi implements ActivationApi {
  ActivationResult activateResult =
      const ActivationResult.failure(ActivationError.codeNotFound);
  ActivationResult restoreResult =
      const ActivationResult.failure(ActivationError.codeNotFound);
  ActivationStatusResult statusResult =
      const ActivationStatusResult.failure(ActivationError.network);
  final List<(String, String)> activateCalls = [];
  final List<(String, String)> restoreCalls = [];
  final List<(String, String)> statusCalls = [];

  @override
  Future<ActivationResult> activate(String code, String deviceId) async {
    activateCalls.add((code, deviceId));
    return activateResult;
  }

  bool lastRestoreIsOrderNo = false;
  RemoteConfig? config;
  int configCalls = 0;

  @override
  Future<ActivationResult> restore(String code, String deviceId,
      {bool isOrderNo = false}) async {
    restoreCalls.add((code, deviceId));
    lastRestoreIsOrderNo = isOrderNo;
    return restoreResult;
  }

  @override
  Future<RemoteConfig?> fetchConfig() async {
    configCalls++;
    return config;
  }

  @override
  Future<ActivationStatusResult> status(String deviceId, String token) async {
    statusCalls.add((deviceId, token));
    return statusResult;
  }
}

void main() {
  group('激活码规范化与格式校验', () {
    test('去空格转大写，保留连字符', () {
      expect(normalizeActivationCode(' abcd-1234 '), 'ABCD1234');
      expect(normalizeActivationCode('abcd1234'), 'ABCD1234');
      expect(normalizeActivationCode('ab cd\tef'), 'ABCDEF');
    });

    test('格式校验宽松拦截明显输错的码', () {
      expect(isValidActivationCodeFormat('ABCD1234'), isTrue);
      expect(isValidActivationCodeFormat('ABCDEF'), isTrue);
      expect(isValidActivationCodeFormat('AB!'), isFalse);
      expect(isValidActivationCodeFormat('AB'), isFalse);
      expect(validateActivationCode('AB'), ActivationCodeFormatError.tooShort);
      expect(validateActivationCode(''), ActivationCodeFormatError.empty);
      expect(validateActivationCode('ABC!23'),
          ActivationCodeFormatError.invalidCharacters);
      expect(isValidActivationCodeFormat(''), isFalse);
    });

    test('设备 UUID 是 v4 格式', () {
      final id = generateDeviceUuid();
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(id),
        isTrue,
      );
    });
  });

  group('激活码权益', () {
    test('激活成功权益立即生效并持久化，设备标识稳定复用', () async {
      final settings = _FakeSettings();
      final api = _FakeActivationApi()
        ..activateResult = ActivationResult.success(
          token: 'token-1',
          plan: SubscriptionPlan.yearly,
          expiresAt: DateTime(2027, 12, 12),
        );
      var now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore(),
        activationApi: api,
        clock: () => now,
      );
      await service.initialize();
      expect(service.state.canWrite, isFalse);

      // 小写带空格输入，发出的是规范化后的码。
      final result = await service.activateWithCode(' abcd-1234 ');
      expect(result.ok, isTrue);
      expect(api.activateCalls.single.$1, 'ABCD1234');
      expect(service.state.status, EntitlementStatus.subscribed);
      expect(service.state.plan, SubscriptionPlan.yearly);
      expect(service.state.subscriptionExpiresAt, DateTime(2027, 12, 12));
      expect(service.state.activationExpiresAt, DateTime(2027, 12, 12));
      expect(service.state.canWrite, isTrue);
      expect(settings.store[SettingKeys.subActivationToken], 'token-1');
      expect(settings.store[SettingKeys.subActivationPlan], 'yearly');
      expect(settings.store[SettingKeys.subActivationExpiryMs], isNotNull);

      // 设备标识持久化，重启（新服务实例）复用同一个。
      final deviceId = settings.store[SettingKeys.subDeviceId];
      expect(deviceId, isNotNull);
      expect(api.activateCalls.single.$2, deviceId);
      final relaunched = EntitlementService(
        settings: settings,
        store: _FakeStore(),
        activationApi: api,
        clock: () => now,
      );
      await relaunched.initialize();
      expect(await relaunched.deviceId(), deviceId);
      // 离线重启按本地到期判断已订阅。
      expect(relaunched.state.status, EntitlementStatus.subscribed);

      // 到期 + 宽限期后回只读（试用从未激活则不可写）。
      now = DateTime(2027, 12, 16);
      final expired = await relaunched.refresh();
      expect(expired.canWrite, isFalse);
      service.dispose();
      relaunched.dispose();
    });

    test('激活失败按错误码返回，权益不变；格式不对不发请求', () async {
      final api = _FakeActivationApi();
      final service = EntitlementService(
        settings: _FakeSettings(),
        store: _FakeStore(),
        activationApi: api,
        clock: () => DateTime(2026, 12, 12),
      );
      await service.initialize();
      for (final error in [
        ActivationError.codeNotFound,
        ActivationError.codeUsedOtherDevice,
        ActivationError.codeRevoked,
        ActivationError.rateLimited,
        ActivationError.network,
      ]) {
        api.activateResult = ActivationResult.failure(error);
        final result = await service.activateWithCode('ABCD-1234');
        expect(result.ok, isFalse);
        expect(result.error, error);
        expect(service.state.canWrite, isFalse);
      }
      final callsBefore = api.activateCalls.length;
      final bad = await service.activateWithCode('ab!');
      expect(bad.error, ActivationError.invalidRequest);
      expect(api.activateCalls.length, callsBefore);
      service.dispose();
    });

    test('后台错误码全部映射，不再笼统 unknown', () {
      // 2026-12-13 恢复失败回归：code_expired/order_not_found/
      // transfer_*/code_wrong_app 等此前未映射，界面只显示
      // 「激活失败，请稍后再试」，无法定位。
      expect(activationErrorOf('code_expired'), ActivationError.codeExpired);
      expect(activationErrorOf('order_not_found'), ActivationError.orderNotFound);
      expect(activationErrorOf('transfer_limit'), ActivationError.transferLimit);
      expect(
          activationErrorOf('transfer_cooldown'), ActivationError.transferCooldown);
      expect(activationErrorOf('code_wrong_app'), ActivationError.codeWrongApp);
      expect(activationErrorOf('app_not_found'), ActivationError.appUnavailable);
      expect(activationErrorOf('app_disabled'), ActivationError.appUnavailable);
      expect(
          activationErrorOf('server_misconfigured'), ActivationError.serverError);
      expect(activationErrorOf('rate_limited'), ActivationError.rateLimited);
      expect(activationErrorOf('code_not_found'), ActivationError.codeNotFound);
      expect(activationErrorOf('code_revoked'), ActivationError.codeRevoked);
    });

    test('异设备转移到本机走 restore，成功生效', () async {
      final api = _FakeActivationApi()
        ..activateResult =
            const ActivationResult.failure(ActivationError.codeUsedOtherDevice)
        ..restoreResult = ActivationResult.success(
          token: 'token-2',
          plan: SubscriptionPlan.monthly,
          expiresAt: DateTime(2027, 1, 12),
        );
      final service = EntitlementService(
        settings: _FakeSettings(),
        store: _FakeStore(),
        activationApi: api,
        clock: () => DateTime(2026, 12, 12),
      );
      await service.initialize();
      expect((await service.activateWithCode('ABCD-1234')).error,
          ActivationError.codeUsedOtherDevice);
      final moved = await service.restoreWithCode('ABCD-1234');
      expect(moved.ok, isTrue);
      expect(api.restoreCalls.single.$1, 'ABCD1234');
      expect(service.state.status, EntitlementStatus.subscribed);
      expect(service.state.plan, SubscriptionPlan.monthly);
      service.dispose();
    });

    test('激活码与谷歌订阅/试用叠加取最晚到期', () async {
      final settings = _FakeSettings();
      final store = _FakeStore();
      final api = _FakeActivationApi()
        ..activateResult = ActivationResult.success(
          token: 'token-1',
          plan: SubscriptionPlan.monthly,
          expiresAt: DateTime(2027, 1, 12),
        );
      var now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: settings,
        store: store,
        activationApi: api,
        clock: () => now,
      );
      await service.initialize();
      await service.activateTrial();
      // 谷歌年付（到期约 2027-12-12）+ 激活码月付（2027-01-12）：
      // 生效到期取最晚的谷歌年付。
      store.controller.add([
        StorePurchase(
          productId: 'todays_pro_yearly',
          status: PurchaseStatus.purchased,
          transactionDate: now,
        ),
      ]);
      await Future<void>.delayed(Duration.zero);
      await service.activateWithCode('ABCD-1234');
      expect(service.state.plan, SubscriptionPlan.yearly);
      expect(service.state.subscriptionExpiresAt!.year, 2027);
      expect(service.state.subscriptionExpiresAt!.month, 12);
      expect(service.state.activationExpiresAt, DateTime(2027, 1, 12));

      // 激活码先过期、谷歌还生效：仍已订阅。
      now = DateTime(2027, 2, 1);
      expect((await service.refresh()).status, EntitlementStatus.subscribed);
      // 两者都过期且试用早已结束：只读。
      now = DateTime(2028, 1, 1);
      final expired = await service.refresh();
      expect(expired.status, EntitlementStatus.expiredReadOnly);
      expect(expired.canWrite, isFalse);
      service.dispose();
    });

    test('激活码过期但试用还在：试用权益继续', () async {
      final api = _FakeActivationApi()
        ..activateResult = ActivationResult.success(
          token: 'token-1',
          plan: SubscriptionPlan.monthly,
          expiresAt: DateTime(2026, 12, 14),
        );
      var now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: _FakeSettings(),
        store: _FakeStore(),
        activationApi: api,
        clock: () => now,
      );
      await service.initialize();
      await service.activateWithCode('ABCD-1234');
      await service.activateTrial();
      // 激活码到期且宽限期已过，试用（到 12-19）还在。
      now = DateTime(2026, 12, 18);
      final state = await service.refresh();
      expect(state.status, EntitlementStatus.trial);
      expect(state.canWrite, isTrue);
      service.dispose();
    });
  });

  group('后台状态核对（status）', () {
    Future<({EntitlementService service, _FakeSettings settings})> seeded(
      _FakeActivationApi api, {
      required DateTime Function() clock,
    }) async {
      final settings = _FakeSettings({
        SettingKeys.subDeviceId: 'device-1',
        SettingKeys.subActivationToken: 'token-1',
        SettingKeys.subActivationPlan: 'yearly',
        SettingKeys.subActivationExpiryMs:
            DateTime(2027, 12, 12).millisecondsSinceEpoch.toString(),
        // 试用早已结束，降级后应回只读。
        SettingKeys.subTrialStartMs:
            DateTime(2026, 11, 1).millisecondsSinceEpoch.toString(),
      });
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore(),
        activationApi: api,
        clock: clock,
      );
      await service.initialize();
      // initialize 会节流核对一次，等它跑完。
      await Future<void>.delayed(Duration.zero);
      return (service: service, settings: settings);
    }

    test('网络失败保留本地到期不锁人，且节流不重复请求', () async {
      final api = _FakeActivationApi(); // status 默认 network 失败
      final now = DateTime(2026, 12, 12, 10);
      final (:service, settings: _) = await seeded(api, clock: () => now);
      expect(api.statusCalls.length, 1);
      expect(service.state.status, EntitlementStatus.subscribed);
      expect(service.state.canWrite, isTrue);
      // 节流期内再打开订阅页不重复请求。
      await service.refreshActivationStatus();
      expect(api.statusCalls.length, 1);
      // force 可绕过节流。
      await service.refreshActivationStatus(force: true);
      expect(api.statusCalls.length, 2);
      expect(service.state.canWrite, isTrue);
      service.dispose();
    });

    test('revoked / transferred 才降级，invalid_token 不锁人', () async {
      var now = DateTime(2026, 12, 12, 10);
      final api = _FakeActivationApi()
        ..statusResult =
            const ActivationStatusResult.failure(ActivationError.invalidToken);
      final (:service, :settings) = await seeded(api, clock: () => now);
      expect(service.state.canWrite, isTrue);

      api.statusResult = const ActivationStatusResult.success(
          status: ActivationStatus.revoked);
      await service.refreshActivationStatus(force: true);
      expect(service.state.status, EntitlementStatus.expiredReadOnly);
      expect(service.state.canWrite, isFalse);
      expect(settings.store[SettingKeys.subActivationToken], isNull);
      service.dispose();

      // transferred 同样降级。
      now = DateTime(2026, 12, 12, 11);
      final api2 = _FakeActivationApi()
        ..statusResult = const ActivationStatusResult.success(
            status: ActivationStatus.transferred);
      final second = await seeded(api2, clock: () => now);
      expect(second.service.state.canWrite, isFalse);
      expect(second.settings.store[SettingKeys.subActivationToken], isNull);
      second.service.dispose();
    });

    test('active 以后台到期为准更新，成功核对后节流 6 小时', () async {
      var now = DateTime(2026, 12, 12, 10);
      final api = _FakeActivationApi()
        ..statusResult = ActivationStatusResult.success(
          status: ActivationStatus.active,
          plan: SubscriptionPlan.yearly,
          expiresAt: DateTime(2028, 6, 1),
        );
      final (:service, settings: _) = await seeded(api, clock: () => now);
      expect(service.state.activationExpiresAt, DateTime(2028, 6, 1));
      expect(api.statusCalls.length, 1);
      now = now.add(const Duration(hours: 3));
      await service.refreshActivationStatus();
      expect(api.statusCalls.length, 1);
      now = now.add(const Duration(hours: 4));
      await service.refreshActivationStatus();
      expect(api.statusCalls.length, 2);
      service.dispose();
    });
  });

  group('HttpActivationApi（loopback 假后台）', () {
    late HttpServer server;
    late String baseUrl;
    final requests = <(String, Map<String, dynamic>)>[];

    setUp(() async {
      requests.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      baseUrl = 'http://${server.address.host}:${server.port}';
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        requests
            .add((request.uri.path, jsonDecode(body) as Map<String, dynamic>));
        final code = (jsonDecode(body) as Map<String, dynamic>)['code'];
        Map<String, Object?> payload;
        var statusCode = 200;
        switch (request.uri.path) {
          case '/api/v1/activate':
            if (code == 'GOOD-CODE') {
              payload = {
                'ok': true,
                'token': 'token-9',
                'plan': 'monthly',
                'expires_at': '2027-01-12T00:00:00.000Z',
              };
            } else if (code == 'USED-CODE') {
              payload = {'ok': false, 'error': 'code_used_other_device'};
            } else {
              payload = {'ok': false, 'error': 'code_not_found'};
            }
          case '/api/v1/restore':
            payload = {
              'ok': true,
              'token': 'token-10',
              'plan': 'yearly',
              'expires_at': '2027-12-12T00:00:00.000Z',
            };
          case '/api/v1/status':
            payload = {
              'ok': true,
              'status': 'active',
              'plan': 'yearly',
              'expires_at': '2027-12-12T00:00:00.000Z',
            };
          default:
            statusCode = 429;
            payload = {'ok': false, 'error': 'rate_limited'};
        }
        request.response
          ..statusCode = statusCode
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(payload));
        await request.response.close();
      });
    });

    tearDown(() async => server.close(force: true));

    test('activate/restore/status 请求体与响应解析', () async {
      final api = HttpActivationApi(baseUrl: baseUrl);
      final ok = await api.activate('GOOD-CODE', 'device-1');
      expect(ok.ok, isTrue);
      expect(ok.token, 'token-9');
      expect(ok.plan, SubscriptionPlan.monthly);
      expect(ok.expiresAt!.toUtc(), DateTime.utc(2027, 1, 12));
      expect(requests.last.$1, '/api/v1/activate');
      expect(requests.last.$2,
          {'code': 'GOOD-CODE', 'device_id': 'device-1', 'app': 'todays'});

      final used = await api.activate('USED-CODE', 'device-1');
      expect(used.error, ActivationError.codeUsedOtherDevice);
      final missing = await api.activate('NOPE-CODE', 'device-1');
      expect(missing.error, ActivationError.codeNotFound);

      final restored = await api.restore('USED-CODE', 'device-1');
      expect(restored.ok, isTrue);
      expect(restored.plan, SubscriptionPlan.yearly);
      expect(requests.last.$1, '/api/v1/restore');

      final status = await api.status('device-1', 'token-9');
      expect(status.ok, isTrue);
      expect(status.status, ActivationStatus.active);
      expect(requests.last.$2,
          {'device_id': 'device-1', 'token': 'token-9', 'app': 'todays'});
    });

    test('连不上后台返回 network 错误不抛异常', () async {
      final api = HttpActivationApi(
        baseUrl: 'http://127.0.0.1:1',
        timeout: const Duration(seconds: 2),
      );
      final result = await api.activate('GOOD-CODE', 'device-1');
      expect(result.ok, isFalse);
      expect(result.error, ActivationError.network);
    });
  });

  group('扩展性与边界', () {
    test('远程配置解析容错：数字价格、嵌套、camelCase、server_time', () {
      final config = RemoteConfig.tryParse({
        'ok': true,
        'config': {
          'afdianUrl': 'https://afdian.com/a/todays',
          'monthly_price': 6,
          'yearlyPrice': '¥48',
          'maintenance_notice': '维护中',
          'min_version': '0.2.0',
          'server_time': '2026-12-12T10:00:00.000Z',
        },
      })!;
      expect(config.afdianPurchaseUrl, 'https://afdian.com/a/todays');
      expect(config.monthlyPrice, '¥6');
      expect(config.yearlyPrice, '¥48');
      expect(config.maintenanceNotice, '维护中');
      expect(config.updateRequired, isTrue);
      expect(config.serverTime, DateTime.utc(2026, 12, 12, 10));
      expect(compareVersions('0.1.14', '0.1.14'), 0);
      expect(compareVersions('0.1.9', '0.1.14'), lessThan(0));
      expect(compareVersions('1.0', '0.9.9'), greaterThan(0));
    });

    test('远程配置拉取失败用本地兜底，成功更新且节流', () async {
      final api = _FakeActivationApi();
      final now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: _FakeSettings(),
        store: _FakeStore(),
        activationApi: api,
        clock: () => now,
      );
      await service.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(service.state.remoteConfig, isNull);
      api.config = const RemoteConfig(monthlyPrice: '¥8');
      await service.refreshRemoteConfig();
      // 节流期内不重复拉。
      expect(api.configCalls, 1);
      expect(service.state.remoteConfig, isNull);
      await service.refreshRemoteConfig(force: true);
      expect(service.state.remoteConfig?.monthlyPrice, '¥8');
      service.dispose();
    });

    test('深链解析：todays://activate?code= 预填规范化，非法返回空', () {
      expect(
        parseActivationDeepLink(Uri.parse('todays://activate?code=abcd-1234')),
        'ABCD1234',
      );
      expect(parseActivationDeepLink(Uri.parse('todays://activate')), isNull);
      expect(
        parseActivationDeepLink(
            Uri.parse('https://example.com/?code=ABCD1234')),
        isNull,
      );
      expect(
        parseActivationDeepLink(Uri.parse('todays://activate?code=ab!')),
        isNull,
      );
    });

    test('订单号恢复：不符合码格式的长输入按 order_no 发送', () async {
      final api = _FakeActivationApi()
        ..restoreResult = ActivationResult.success(
          token: 'token-3',
          plan: SubscriptionPlan.yearly,
          expiresAt: DateTime.utc(2027, 12, 12),
        );
      final service = EntitlementService(
        settings: _FakeSettings(),
        store: _FakeStore(),
        activationApi: api,
        clock: () => DateTime(2026, 12, 12),
      );
      await service.initialize();
      final result = await service.restoreWithCode('2026121200012345');
      // 纯数字长串本身符合码格式，按 code 发送也可以；
      // 带符号的订单号走 order_no。
      expect(result.ok, isTrue);
      await service.restoreWithCode('ORDER-2026/001');
      expect(api.lastRestoreIsOrderNo, isTrue);
      expect(api.restoreCalls.last.$1, 'ORDER-2026/001');
      service.dispose();
    });

    test('宽限期：本地到期后未确认过期不锁人，后台确认 expired 后只读', () async {
      final settings = _FakeSettings({
        SettingKeys.subDeviceId: 'device-1',
        SettingKeys.subActivationToken: 'token-1',
        SettingKeys.subActivationPlan: 'monthly',
        SettingKeys.subActivationExpiryMs:
            DateTime.utc(2026, 12, 11).millisecondsSinceEpoch.toString(),
        SettingKeys.subTrialStartMs:
            DateTime(2026, 11, 1).millisecondsSinceEpoch.toString(),
      });
      final api = _FakeActivationApi(); // status 网络失败
      var now = DateTime(2026, 12, 12, 10); // 到期后 1 天，宽限内
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore(),
        activationApi: api,
        clock: () => now,
      );
      await service.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(service.state.canWrite, isTrue);
      // 宽限期外（到期后 4 天）且仍无后台确认：只读。
      now = DateTime(2026, 12, 16);
      expect((await service.refresh()).canWrite, isFalse);
      // 回到宽限内，后台明确确认 expired：立即只读不再宽限。
      now = DateTime(2026, 12, 12, 12);
      api.statusResult = ActivationStatusResult.success(
        status: ActivationStatus.expired,
        plan: SubscriptionPlan.monthly,
        expiresAt: DateTime.utc(2026, 12, 11),
      );
      await service.refreshActivationStatus(force: true);
      expect(service.state.canWrite, isFalse);
      expect(settings.store[SettingKeys.subActivationExpiredConfirmed], 'true');
      service.dispose();
    });

    test('server_time 校准：设备时钟调快不误锁，调慢不延长', () async {
      final settings = _FakeSettings({
        SettingKeys.subDeviceId: 'device-1',
        SettingKeys.subActivationToken: 'token-1',
        SettingKeys.subActivationPlan: 'yearly',
        SettingKeys.subActivationExpiryMs:
            DateTime.utc(2027, 12, 12).millisecondsSinceEpoch.toString(),
        SettingKeys.subTrialStartMs:
            DateTime(2026, 11, 1).millisecondsSinceEpoch.toString(),
      });
      final api = _FakeActivationApi()
        ..statusResult = ActivationStatusResult.success(
          status: ActivationStatus.active,
          plan: SubscriptionPlan.yearly,
          expiresAt: DateTime.utc(2027, 12, 12),
          serverTime: DateTime.utc(2026, 12, 12, 10),
        );
      // 设备时钟被调到 2028 年（已过到期日）。
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore(),
        activationApi: api,
        clock: () => DateTime(2028, 6, 1),
      );
      await service.initialize();
      await Future<void>.delayed(Duration.zero);
      // status 带 server_time 校准后，权益恢复。
      expect(service.state.canWrite, isTrue);
      expect((await service.refresh()).canWrite, isTrue);
      service.dispose();
    });

    test('状态核对失败指数退避：10 分钟内不重试，之后可重试', () async {
      final settings = _FakeSettings({
        SettingKeys.subDeviceId: 'device-1',
        SettingKeys.subActivationToken: 'token-1',
        SettingKeys.subActivationPlan: 'yearly',
        SettingKeys.subActivationExpiryMs:
            DateTime.utc(2027, 12, 12).millisecondsSinceEpoch.toString(),
      });
      final api = _FakeActivationApi(); // status 网络失败
      var now = DateTime(2026, 12, 12, 10);
      final service = EntitlementService(
        settings: settings,
        store: _FakeStore(),
        activationApi: api,
        clock: () => now,
      );
      await service.initialize();
      await Future<void>.delayed(Duration.zero);
      expect(api.statusCalls.length, 1);
      now = now.add(const Duration(minutes: 5));
      await service.refreshActivationStatus();
      expect(api.statusCalls.length, 1);
      now = now.add(const Duration(minutes: 6));
      await service.refreshActivationStatus();
      expect(api.statusCalls.length, 2);
      // 第二次失败后退避翻倍（20 分钟）。
      now = now.add(const Duration(minutes: 15));
      await service.refreshActivationStatus();
      expect(api.statusCalls.length, 2);
      now = now.add(const Duration(minutes: 6));
      await service.refreshActivationStatus();
      expect(api.statusCalls.length, 3);
      service.dispose();
    });
  });
}
