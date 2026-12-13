import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';

/// 爱发电激活码渠道配置与后台接口（2026-12-12 用户确认方案）。
///
/// 国内版走爱发电卖激活码：用户在爱发电付款后拿到激活码，
/// 回 App 输入激活码，后台校验后下发 token 与到期时间，
/// 到期后需手动续费购买新激活码，不会自动扣款。
///
/// 接口版本化：App 只调 /api/v1/*（activate / status /
/// restore / config），后台同时保留旧 /api/* 兼容老版本；
/// 以后接口大改走 /api/v2，不要改 v1 的字段语义。
///
/// 渠道开关 [afdianEnabled] 控制爱发电入口（购买入口 +
/// 输入激活码入口 + 相关文案）的显隐：
/// - 默认开启（国内版）；
/// - Google Play 构建时必须关闭。Play 政策要求数字商品
///   必须走 Google Play Billing，App 内不得引导用户到
///   外部渠道付款，Play 版只保留谷歌订阅。
class SubscriptionChannelConfig {
  SubscriptionChannelConfig._();

  /// 爱发电渠道开关。默认开启（国内版）；
  /// Google Play 构建时改为 false（政策原因见上）。
  static const bool afdianEnabled = true;

  /// 激活码后台地址（可配置常量）。后台已部署上线
  /// （Cloudflare Worker + D1，管理后台
  /// https://afdian.kusteo.com/admin），API 走正式域名；
  /// 备用地址 https://api.afdian.471223.xyz 同一 Worker。
  static const String apiBaseUrl = 'https://api.afdian.kusteo.com';

  /// 当前 App 版本（与 pubspec version、关于页写死版本同步），
  /// 用于远程配置 min_version 的最低版本提示判断。
  static const String currentVersion = '0.1.20';

  /// 爱发电渠道价格（2026-12-12 用户确认：月付 ¥6/31 天、
  /// 年付一次付 ¥60/365 天，折合每月 ¥5）。
  /// 只用于爱发电渠道卡片展示，实际付款金额以爱发电方案为准；
  /// 远程配置下发价格时以远程为准，拉取失败用这里兜底。
  static const String afdianMonthlyPrice = '¥6';
  static const String afdianYearlyPrice = '¥60';

  /// 爱发电购买激活码链接（可配置常量）：用户爱发电主页
  /// （2026-12-12 提供）。
  ///
  /// 方案目前是隐藏状态，先链主页；方案公开后可换成
  /// 方案直达链接。
  /// 远程配置下发 afdian_url 时以远程为准，不用发版。
  static const String afdianPurchaseUrl = 'https://afdian.com/a/Cr4sh';

  /// 激活码到期宽限期：本地到期后、且后台尚未明确确认
  /// expired/revoked/transferred 时，宽限期内不锁付费用户
  /// （无网/后台宕机/刚到期忘了续费都先放行，界面仍显示
  /// 真实到期日）。后台明确确认过期后不再宽限。
  static const Duration activationGracePeriod = Duration(days: 3);
}

/// 远程配置（GET /api/v1/config）：爱发电链接、价格展示、
/// 维护公告、最低版本提示。拉取失败/字段缺失一律用本地
/// 常量兜底，绝不阻塞使用、不锁任何功能。
///
/// 后台响应约定（字段都可选，App 容错解析 snake_case 与
/// camelCase、顶层或 config 嵌套）：
/// {ok:true, afdian_url, monthly_price, yearly_price,
///  maintenance_notice, min_version, server_time}
/// 价格可以是数字（6 / 48）或带符号字符串（"¥6"）。
class RemoteConfig {
  const RemoteConfig({
    this.afdianPurchaseUrl,
    this.monthlyPrice,
    this.yearlyPrice,
    this.maintenanceNotice,
    this.minVersion,
    this.latestVersion,
    this.forceUpdate = false,
    this.forceUpdateMessage,
    this.serverTime,
  });

  final String? afdianPurchaseUrl;
  final String? monthlyPrice;
  final String? yearlyPrice;
  final String? maintenanceNotice;
  final String? minVersion;
  final String? latestVersion;
  final bool forceUpdate;
  final String? forceUpdateMessage;

  /// 公告（announcement 与 maintenance_notice 同义，后台下发）。
  String? get announcement => maintenanceNotice;

  /// 后台服务器时间（UTC），用于校准设备时钟（见权益服务）。
  final DateTime? serverTime;

  /// 远程最低版本是否高于当前版本（需要提示升级）。
  bool get updateRequired =>
      minVersion != null &&
      compareVersions(minVersion!, SubscriptionChannelConfig.currentVersion) >
          0;

  /// 低于最低版本 → 强制更新（后台 force_update 标记或最低版本
  /// 高于当前版本都算；文案优先 forceUpdateMessage）。
  bool get forceUpdateRequired => updateRequired;

  /// 有更新的非强制版本（设置页提示用）。
  bool get hasNewVersion =>
      !forceUpdateRequired &&
      latestVersion != null &&
      compareVersions(
              latestVersion!, SubscriptionChannelConfig.currentVersion) >
          0;

  static RemoteConfig? tryParse(Map<String, dynamic> json) {
    final nested = json['config'];
    final map = nested is Map<String, dynamic> ? nested : json;
    String? str(List<String> keys) {
      for (final key in keys) {
        final value = map[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      return null;
    }

    String? price(List<String> keys) {
      for (final key in keys) {
        final value = map[key];
        if (value is num) {
          final text = value == value.roundToDouble()
              ? value.toInt().toString()
              : value.toString();
          return '¥$text';
        }
        if (value is String && value.trim().isNotEmpty) return value.trim();
      }
      return null;
    }

    final serverTimeRaw = str(['server_time', 'serverTime']);
    return RemoteConfig(
      afdianPurchaseUrl: str(['afdian_url', 'afdianUrl', 'afdian_link']),
      monthlyPrice: price(['monthly_price', 'monthlyPrice']),
      yearlyPrice: price(['yearly_price', 'yearlyPrice']),
      maintenanceNotice: str([
        'announcement',
        'maintenance_notice',
        'maintenanceNotice',
        'notice'
      ]),
      minVersion: str(['min_app_version', 'min_version', 'minVersion']),
      latestVersion: str(['latest_version', 'latestVersion']),
      forceUpdate: map['force_update'] == true || map['forceUpdate'] == true,
      forceUpdateMessage: str(['force_update_message', 'forceUpdateMessage']),
      serverTime:
          serverTimeRaw == null ? null : DateTime.tryParse(serverTimeRaw),
    );
  }
}

/// 版本号比较：按点分段比数字，缺段按 0，非数字段忽略。
/// 返回 >0 表示 a 比 b 新。
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .split('.')
      .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
      .toList();
  final pa = parts(a);
  final pb = parts(b);
  for (var i = 0; i < max(pa.length, pb.length); i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

/// 激活码失败原因（与后台 error 码一一对应，另加本地网络失败）。
enum ActivationError {
  codeNotFound,
  codeUsedOtherDevice,
  codeRevoked,
  codeExpired,
  orderNotFound,
  transferLimit,
  transferCooldown,
  codeWrongApp,
  appUnavailable,
  serverError,
  rateLimited,
  invalidRequest,
  invalidToken,

  /// 网络不通 / 超时 / 后台返回无法解析。
  network,
  unknown,
}

ActivationError activationErrorOf(String? code) => switch (code) {
      'code_not_found' => ActivationError.codeNotFound,
      'code_used_other_device' => ActivationError.codeUsedOtherDevice,
      'code_revoked' => ActivationError.codeRevoked,
      'code_expired' => ActivationError.codeExpired,
      'order_not_found' => ActivationError.orderNotFound,
      'transfer_limit' => ActivationError.transferLimit,
      'transfer_cooldown' => ActivationError.transferCooldown,
      'code_wrong_app' => ActivationError.codeWrongApp,
      'app_not_found' || 'app_disabled' => ActivationError.appUnavailable,
      'server_misconfigured' => ActivationError.serverError,
      'rate_limited' => ActivationError.rateLimited,
      'invalid_request' => ActivationError.invalidRequest,
      'invalid_token' => ActivationError.invalidToken,
      _ => ActivationError.unknown,
    };

/// activate / restore 的结果。失败时只有 [error]，
/// 成功时带回 token、方案与到期时间。
/// 到期时间是 UTC instant，存储用 epoch 毫秒，
/// 界面展示时转本地时间。
class ActivationResult {
  const ActivationResult._({
    required this.ok,
    this.token,
    this.plan,
    this.expiresAt,
    this.error,
    this.serverTime,
  });

  const ActivationResult.success({
    required String token,
    required SubscriptionPlan plan,
    required DateTime expiresAt,
    DateTime? serverTime,
  }) : this._(
          ok: true,
          token: token,
          plan: plan,
          expiresAt: expiresAt,
          serverTime: serverTime,
        );

  const ActivationResult.failure(ActivationError error)
      : this._(ok: false, error: error);

  final bool ok;
  final String? token;
  final SubscriptionPlan? plan;
  final DateTime? expiresAt;
  final ActivationError? error;

  /// 后台服务器时间（可选），用于时钟校准。
  final DateTime? serverTime;
}

/// 后台对已激活权益的状态判断。
enum ActivationStatus { active, expired, revoked, transferred }

/// status 接口结果。网络失败时 [ok] 为 false 且
/// [error] 为 network，调用方必须保留本地权益不锁人。
class ActivationStatusResult {
  const ActivationStatusResult._({
    required this.ok,
    this.status,
    this.plan,
    this.expiresAt,
    this.error,
    this.serverTime,
  });

  const ActivationStatusResult.success({
    required ActivationStatus status,
    SubscriptionPlan? plan,
    DateTime? expiresAt,
    DateTime? serverTime,
  }) : this._(
          ok: true,
          status: status,
          plan: plan,
          expiresAt: expiresAt,
          serverTime: serverTime,
        );

  const ActivationStatusResult.failure(ActivationError error)
      : this._(ok: false, error: error);

  final bool ok;
  final ActivationStatus? status;
  final SubscriptionPlan? plan;
  final DateTime? expiresAt;
  final ActivationError? error;

  /// 后台服务器时间（可选），用于时钟校准。
  final DateTime? serverTime;
}

/// 激活码后台接口抽象：真实实现走 HTTPS，测试用替身，
/// 不要在测试里真联网。
abstract class ActivationApi {
  /// POST /api/v1/activate {code, device_id}
  Future<ActivationResult> activate(String code, String deviceId);

  /// POST /api/v1/restore {code 或 order_no, device_id}
  /// （转移到本机 / 卸载重装、换机、清数据后恢复）。
  Future<ActivationResult> restore(String codeOrOrderNo, String deviceId,
      {bool isOrderNo = false});

  /// POST /api/v1/status {device_id, token}
  Future<ActivationStatusResult> status(String deviceId, String token);

  /// GET /api/v1/config 远程配置；失败返回 null 用本地兜底。
  Future<RemoteConfig?> fetchConfig();
}

/// 激活码规范化（粘贴容错）：去全部空白（首尾/中间）、
/// 去连字符、转大写。大小写、空格、连字符缺失/多余
/// 都归一成同一形式。后台存储与比对必须用同样的
/// 规范化形式（无空格无连字符大写），否则对不上。
String normalizeActivationCode(String raw) =>
    raw.replaceAll(RegExp(r'[\s-]+'), '').toUpperCase();

/// 激活码格式问题分类（界面按类给定位提示）。
enum ActivationCodeFormatError { empty, tooShort, tooLong, invalidCharacters }

/// 格式校验（本地先拦明显输错的，不浪费后台请求）：
/// 规范化后 6~64 位大写字母/数字。返回 null 表示格式没问题。
/// 后台真实码格式若不同，以后台校验为准，这里只做宽松拦截。
ActivationCodeFormatError? validateActivationCode(String normalized) {
  if (normalized.isEmpty) return ActivationCodeFormatError.empty;
  if (RegExp(r'[^A-Z0-9]').hasMatch(normalized)) {
    return ActivationCodeFormatError.invalidCharacters;
  }
  if (normalized.length < 6) return ActivationCodeFormatError.tooShort;
  if (normalized.length > 64) return ActivationCodeFormatError.tooLong;
  return null;
}

bool isValidActivationCodeFormat(String normalized) =>
    validateActivationCode(normalized) == null;

/// 深链解析预留：todays://activate?code=XXXX。
///
/// 解析与订阅页预填（PaywallPage.initialActivationCode）
/// 已实现并测试；平台侧接线（Android intent-filter +
/// MainActivity 把链接传给 Dart、iOS URL scheme）暂未做，
/// 需要真机验证后再接，避免未验证的原生改动进包。
/// 接线时：拿到 Uri → parseActivationDeepLink → 打开
/// 付费墙并传入 initialActivationCode 自动弹出输入框预填。
String? parseActivationDeepLink(Uri uri) {
  if (uri.scheme != 'todays' || uri.host != 'activate') return null;
  final code = uri.queryParameters['code'];
  if (code == null) return null;
  final normalized = normalizeActivationCode(code);
  return isValidActivationCodeFormat(normalized) ? normalized : null;
}

/// 生成随机 UUID v4 作为设备标识（首次生成后持久化，
/// 见 EntitlementService.deviceId）。不采集任何硬件信息。
String generateDeviceUuid([Random? random]) {
  final rng = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant
  String hex(int start, int end) => bytes
      .sublist(start, end)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

/// HTTPS 实现。用 dart:io 的 HttpClient，不引入 http 包
/// （本项目没有 http 依赖，几个 JSON 接口不值得加新依赖；
/// App 只跑 Android/iOS，dart:io 可用）。
///
/// 超时：连接与响应各 10 秒（config 5 秒），超时按
/// network 失败处理，调用方保留本地权益不锁人。
/// 日志纪律：本类不打日志，绝不记录激活码原文和 token。
class HttpActivationApi implements ActivationApi {
  HttpActivationApi({
    String baseUrl = SubscriptionChannelConfig.apiBaseUrl,
    this.timeout = const Duration(seconds: 10),
  }) : _baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');

  final String _baseUrl;
  final Duration timeout;

  @override
  Future<ActivationResult> activate(String code, String deviceId) =>
      _grant('/api/v1/activate', {'code': code, 'device_id': deviceId, 'app': 'todays'});

  @override
  Future<ActivationResult> restore(String codeOrOrderNo, String deviceId,
          {bool isOrderNo = false}) =>
      _grant('/api/v1/restore', {
        if (isOrderNo) 'order_no': codeOrOrderNo else 'code': codeOrOrderNo,
        'device_id': deviceId,
        'app': 'todays',
      });

  @override
  Future<ActivationStatusResult> status(String deviceId, String token) async {
    final json = await _post('/api/v1/status', {
      'device_id': deviceId,
      'token': token,
      'app': 'todays',
    });
    if (json == null) {
      return const ActivationStatusResult.failure(ActivationError.network);
    }
    if (json['ok'] != true) {
      AppLogger.warn('subscription', '后台状态返回失败：error=${json['error']}');
      return ActivationStatusResult.failure(
          activationErrorOf(json['error']?.toString()));
    }
    final status = switch (json['status']) {
      'active' => ActivationStatus.active,
      'expired' => ActivationStatus.expired,
      'revoked' => ActivationStatus.revoked,
      'transferred' => ActivationStatus.transferred,
      _ => null,
    };
    if (status == null) {
      return const ActivationStatusResult.failure(ActivationError.unknown);
    }
    return ActivationStatusResult.success(
      status: status,
      plan: _planOf(json['plan']),
      expiresAt: _dateOf(json['expires_at']),
      serverTime: _dateOf(json['server_time']),
    );
  }

  @override
  Future<RemoteConfig?> fetchConfig() async {
    final json =
        await _get('/api/v1/config?app=todays', timeout: const Duration(seconds: 5));
    if (json == null) return null;
    return RemoteConfig.tryParse(json);
  }

  Future<ActivationResult> _grant(String path, Map<String, String> body) async {
    final json = await _post(path, body);
    if (json == null) {
      return const ActivationResult.failure(ActivationError.network);
    }
    if (json['ok'] != true) {
      // 只记后台 error 码，绝不记激活码原文/token，便于定位 unknown 来源。
      AppLogger.warn('subscription', '后台返回失败：error=${json['error']}');
      return ActivationResult.failure(
          activationErrorOf(json['error']?.toString()));
    }
    final token = (json['token'] ?? json['access_token']) as String?;
    final plan = _planOf(json['plan']);
    final expiresAt = _dateOf(json['expires_at'] ?? json['expiresAt']);
    if (token == null || plan == null || expiresAt == null) {
      AppLogger.warn('subscription',
          '后台成功响应字段不全：keys=${json.keys.join(',')} plan=${json['plan']}');
    }
    if (token == null || token.isEmpty || plan == null || expiresAt == null) {
      return const ActivationResult.failure(ActivationError.unknown);
    }
    return ActivationResult.success(
      token: token,
      plan: plan,
      expiresAt: expiresAt,
      serverTime: _dateOf(json['server_time']),
    );
  }

  SubscriptionPlan? _planOf(Object? value) => switch (value?.toString()) {
        'monthly' || 'month' => SubscriptionPlan.monthly,
        'yearly' || 'year' || 'annual' => SubscriptionPlan.yearly,
        _ => null,
      };

  /// 解析 ISO8601 为 UTC instant；无时区标记时按 UTC 理解，
  /// 避免把后台时间误当设备本地时间。展示时再转本地。
  DateTime? _dateOf(Object? value) {
    if (value is! String) return null;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return null;
    return parsed.isUtc
        ? parsed
        : DateTime.utc(parsed.year, parsed.month, parsed.day, parsed.hour,
            parsed.minute, parsed.second);
  }

  /// 发 POST 并解析 JSON。任何网络/解析失败返回 null，
  /// 由调用方转成 network 错误；HTTP 非 200 但带 error 码
  /// 的响应（如 429 rate_limited）照常解析。
  Future<Map<String, dynamic>?> _post(
      String path, Map<String, String> body) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request =
          await client.postUrl(Uri.parse('$_baseUrl$path')).timeout(timeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
      final response = await request.close().timeout(timeout);
      return await _decode(response, timeout);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>?> _get(String path,
      {required Duration timeout}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request =
          await client.getUrl(Uri.parse('$_baseUrl$path')).timeout(timeout);
      final response = await request.close().timeout(timeout);
      return await _decode(response, timeout);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>?> _decode(
      HttpClientResponse response, Duration timeout) async {
    final text = await response.transform(utf8.decoder).join().timeout(timeout);
    if (response.statusCode >= 400) {
      AppLogger.warn('subscription',
          '后台 HTTP ${response.statusCode}，响应长度 ${text.length}');
    }
    final decoded = jsonDecode(text);
    return decoded is Map<String, dynamic> ? decoded : null;
  }
}

/// 公告内容哈希（FNV-1a）：关闭公告后持久化哈希，
/// 内容不变不再显示，内容变化才重新显示。
String announcementHash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16);
}
