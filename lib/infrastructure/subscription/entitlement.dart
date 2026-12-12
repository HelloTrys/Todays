import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/infrastructure/subscription/activation.dart';

/// 订阅付费框架（2026-12-12 用户定的商业模式）：
///
/// - 纯订阅：月付 / 年付，7 天免费试用需用户手动激活；
/// - 试用过期且未订阅 → 只读模式（能看旧日记、能导出备份，
///   不能写/改/删，不能用其他写入类功能）；
/// - 付款渠道二选一（见 activation.dart 的渠道开关）：
///   国内版爱发电买激活码手动续费，Play 版谷歌订阅自动续费；
///   激活码权益与试用/谷歌订阅叠加，取最晚到期；
/// - 不做登录系统：谷歌权益绑谷歌账号靠商店恢复购买，
///   激活码权益绑设备标识，换机靠转移到本机；
/// - 商店不可用 / 商品未配置时优雅降级到本地试用计时，不崩。
///
/// 所有功能入口只通过 [EntitlementState.canWrite] 判断，
/// 不要在各页面散落写死试用天数或商品 id。

/// 权益状态机：未激活 →（手动确认）试用中 → 已订阅 / 已过期只读。
enum EntitlementStatus {
  /// 还没手动激活试用（可只读浏览，不自动倒计时）。
  notStarted,

  /// 7 天免费试用中，全功能。
  trial,

  /// 已订阅（月付或年付），全功能。
  subscribed,

  /// 试用过期且未订阅：只读。
  expiredReadOnly,
}

enum SubscriptionPlan { monthly, yearly }

/// 商店商品 id 占位：必须与 Google Play Console 后台创建的
/// 订阅商品 id 完全一致，7 天免费试用是后台给基础方案配的
/// “免费试用”优惠，代码侧不写死试用规则。
class SubscriptionProducts {
  SubscriptionProducts._();
  static const String monthlyId = 'todays_pro_monthly';
  static const String yearlyId = 'todays_pro_yearly';
  static const Set<String> allIds = {monthlyId, yearlyId};

  /// 商店拿不到价格时的占位价（实际以商店返回的本地化价格为准）。
  static const String monthlyPlaceholderPrice = '\$4.99';
  static const String yearlyPlaceholderPrice = '\$29.99';

  static SubscriptionPlan? planOf(String productId) => switch (productId) {
        monthlyId => SubscriptionPlan.monthly,
        yearlyId => SubscriptionPlan.yearly,
        _ => null,
      };

  static String idOf(SubscriptionPlan plan) => switch (plan) {
        SubscriptionPlan.monthly => monthlyId,
        SubscriptionPlan.yearly => yearlyId,
      };
}

/// 商店返回的一个订阅商品（只保留界面需要的字段，
/// 方便测试替身和本地占位）。
class StoreProduct {
  const StoreProduct({
    required this.id,
    required this.price,
    this.rawPrice,
    this.currencyCode,
  });

  final String id;

  /// 商店本地化价格字符串，如 “$4.99” / “¥30.00”。
  final String price;
  final double? rawPrice;
  final String? currencyCode;

  SubscriptionPlan? get plan => SubscriptionProducts.planOf(id);
}

/// 一次购买事件（购买流 / 恢复购买共用）。
class StorePurchase {
  const StorePurchase({
    required this.productId,
    required this.status,
    this.purchaseId,
    this.transactionDate,
    this.pendingComplete = false,
    this.errorMessage,
    this.raw,
  });

  final String productId;
  final PurchaseStatus status;
  final String? purchaseId;
  final DateTime? transactionDate;

  /// 购买成功后需要 acknowledge（completePurchase），
  /// 否则 Play 会在 3 天内自动退款。
  final bool pendingComplete;
  final String? errorMessage;

  /// 原始 PurchaseDetails（真实商店实现回传，确认购买时要用）。
  final PurchaseDetails? raw;
}

/// 商店抽象：真实实现走 Google Play Billing（in_app_purchase），
/// 测试用替身。商店不可用时所有方法都要能安全失败。
abstract class SubscriptionStore {
  Future<bool> isAvailable();
  Future<List<StoreProduct>> queryProducts();
  Stream<List<StorePurchase>> get purchaseStream;

  /// 发起订阅购买；返回 false 表示没能拉起购买流
  /// （商品不存在、商店不可用等），结果以 purchaseStream 为准。
  Future<bool> buy(StoreProduct product);

  /// 恢复购买：结果同样从 purchaseStream 回来。
  Future<void> restore();

  /// 确认购买（acknowledge）。
  Future<void> complete(StorePurchase purchase);
}

/// Google Play Billing 实现（官方 in_app_purchase 包）。
class PlayBillingStore implements SubscriptionStore {
  PlayBillingStore([InAppPurchase? iap]) : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  @override
  Future<bool> isAvailable() async {
    try {
      return await _iap.isAvailable();
    } catch (e) {
      AppLogger.warn('subscription', '商店可用性检查失败（已降级）：$e');
      return false;
    }
  }

  @override
  Future<List<StoreProduct>> queryProducts() async {
    try {
      final response =
          await _iap.queryProductDetails(SubscriptionProducts.allIds);
      if (response.error != null) {
        AppLogger.warn('subscription', '查询订阅商品失败：${response.error!.message}');
      }
      if (response.notFoundIDs.isNotEmpty) {
        AppLogger.warn(
            'subscription', '商店未配置商品：${response.notFoundIDs.join(', ')}');
      }
      // 缓存 ProductDetails 原件，购买时必须用商店返回的对象。
      _detailsCache
        ..clear()
        ..addEntries(response.productDetails.map((d) => MapEntry(d.id, d)));
      return response.productDetails
          .map((d) => StoreProduct(
                id: d.id,
                price: d.price,
                rawPrice: d.rawPrice,
                currencyCode: d.currencyCode,
              ))
          .toList();
    } catch (e) {
      AppLogger.warn('subscription', '查询订阅商品异常（已降级）：$e');
      return const [];
    }
  }

  final Map<String, ProductDetails> _detailsCache = {};

  @override
  Stream<List<StorePurchase>> get purchaseStream =>
      _iap.purchaseStream.map((list) => list.map(_convert).toList());

  StorePurchase _convert(PurchaseDetails d) {
    final millis = int.tryParse(d.transactionDate ?? '');
    return StorePurchase(
      productId: d.productID,
      status: d.status,
      purchaseId: d.purchaseID,
      transactionDate:
          millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis),
      pendingComplete: d.pendingCompletePurchase,
      errorMessage: d.error?.message,
      raw: d,
    );
  }

  @override
  Future<bool> buy(StoreProduct product) async {
    try {
      var details = _detailsCache[product.id];
      if (details == null) {
        await queryProducts();
        details = _detailsCache[product.id];
      }
      if (details == null) {
        AppLogger.warn('subscription', '购买失败：商店没有商品 ${product.id}');
        return false;
      }
      // 订阅也走 buyNonConsumable；7 天试用是后台优惠配置，
      // 用户在 Play 购买弹窗里看到试用条款后确认。
      return await _iap.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: details),
      );
    } catch (e) {
      AppLogger.warn('subscription', '发起购买异常（已降级）：$e');
      return false;
    }
  }

  @override
  Future<void> restore() async {
    try {
      await _iap.restorePurchases();
    } catch (e) {
      AppLogger.warn('subscription', '恢复购买异常（已降级）：$e');
    }
  }

  @override
  Future<void> complete(StorePurchase purchase) async {
    final raw = purchase.raw;
    if (raw == null) return;
    try {
      await _iap.completePurchase(raw);
    } catch (e) {
      AppLogger.warn('subscription', '确认购买（acknowledge）失败：$e');
    }
  }
}

/// 当前权益快照。界面和功能入口只读这个对象。
class EntitlementState {
  const EntitlementState({
    this.status = EntitlementStatus.notStarted,
    this.trialEndsAt,
    this.plan,
    this.subscriptionExpiresAt,
    this.activationPlan,
    this.activationExpiresAt,
    this.remoteConfig,
    this.developerMode = false,
    this.storeAvailable = false,
    this.products = const [],
    this.loaded = false,
  });

  final EntitlementStatus status;

  /// 试用到期时间；非空表示试用已手动激活过（哪怕已结束）。
  final DateTime? trialEndsAt;

  /// 生效中的订阅方案（谷歌/激活码取到期最晚的那个）。
  final SubscriptionPlan? plan;

  /// 生效中的订阅到期时间：谷歌订阅为估算（见
  /// EntitlementService 说明），激活码为后台下发，
  /// 两者取最晚。
  final DateTime? subscriptionExpiresAt;

  /// 爱发电激活码的方案与到期时间（无激活码权益时为空）。
  final SubscriptionPlan? activationPlan;
  final DateTime? activationExpiresAt;

  /// 远程配置（拉取失败为空，界面用本地常量兜底）。
  final RemoteConfig? remoteConfig;

  /// 开发者模式：权益视为已订阅（用户本人测试用，隐藏开关）。
  final bool developerMode;
  final bool storeAvailable;
  final List<StoreProduct> products;

  /// 权益是否已从本地加载完成（加载前不要弹付费墙）。
  final bool loaded;

  /// 能否写入（写日记、改心情、自定义通知、插件等）。
  bool get canWrite =>
      developerMode ||
      status == EntitlementStatus.trial ||
      status == EntitlementStatus.subscribed;
  // 未激活时只读浏览：不自动开始 7 天倒计时，写入入口会引导
  // 用户到付费墙手动确认激活，确认当天才起算。

  bool get isReadOnly => loaded && !canWrite;

  /// 试用剩余天数（向上取整，试用中至少 1；非试用为 0）。
  int trialDaysLeft(DateTime now) {
    if (status != EntitlementStatus.trial || trialEndsAt == null) return 0;
    final diff = trialEndsAt!.difference(now);
    if (diff.isNegative) return 0;
    final days = (diff.inMinutes / (24 * 60)).ceil();
    return days < 1 ? 1 : days;
  }

  /// 试用是否已激活过且已结束（订阅页试用卡变灰不可选）。
  bool trialEnded(DateTime now) =>
      trialEndsAt != null && !trialEndsAt!.isAfter(now);

  StoreProduct? productOf(SubscriptionPlan plan) {
    for (final p in products) {
      if (p.plan == plan) return p;
    }
    return null;
  }

  /// 界面显示价：商店本地化价格优先，拿不到用占位价。
  String priceOf(SubscriptionPlan plan) =>
      productOf(plan)?.price ??
      (plan == SubscriptionPlan.monthly
          ? SubscriptionProducts.monthlyPlaceholderPrice
          : SubscriptionProducts.yearlyPlaceholderPrice);

  EntitlementState copyWith({
    EntitlementStatus? status,
    DateTime? trialEndsAt,
    SubscriptionPlan? plan,
    DateTime? subscriptionExpiresAt,
    SubscriptionPlan? activationPlan,
    DateTime? activationExpiresAt,
    RemoteConfig? remoteConfig,
    bool? developerMode,
    bool? storeAvailable,
    List<StoreProduct>? products,
    bool? loaded,
  }) {
    return EntitlementState(
      status: status ?? this.status,
      trialEndsAt: trialEndsAt ?? this.trialEndsAt,
      plan: plan ?? this.plan,
      subscriptionExpiresAt:
          subscriptionExpiresAt ?? this.subscriptionExpiresAt,
      activationPlan: activationPlan ?? this.activationPlan,
      activationExpiresAt: activationExpiresAt ?? this.activationExpiresAt,
      remoteConfig: remoteConfig ?? this.remoteConfig,
      developerMode: developerMode ?? this.developerMode,
      storeAvailable: storeAvailable ?? this.storeAvailable,
      products: products ?? this.products,
      loaded: loaded ?? this.loaded,
    );
  }
}

/// 付费墙/设置页要弹的提示（文案 key 由界面本地化）。
enum SubscriptionNotice {
  purchaseSuccess,
  purchaseCancelled,
  purchaseFailed,
  purchasePending,
  restoreDone,
  restoreNone,
  storeUnavailable,
}

/// 权益服务：试用计时 + 订阅状态 + 开发者模式，统一入口。
///
/// 持久化键见 SettingKeys.sub*。防改系统时间作弊做基础处理：
/// 记录“上次见到的最大时间”，有效时间取 max(现在, 上次最大)，
/// 把系统时间往回调不会让试用变长。
///
/// 订阅到期时间说明：in_app_purchase 不回传 Play 的订阅到期时间，
/// 这里按交易时间 + 1 个月 / 1 年估算并持久化，保证离线启动
/// 仍能判断权益；每次启动都会向商店恢复查询刷新状态，
/// 续费后交易时间更新、到期时间顺延。正式上线后如需精确
/// 到期/宽限期处理，应接 Play 服务端通知（RTDN）校验，
/// 本框架预留了状态机位置。
///
/// 激活码权益：后台下发的到期时间为准，本地持久化 token/
/// plan/expires_at，离线按本地到期判断；启动或打开订阅页时
/// 节流向后台核对，网络失败保留本地权益，后台明确返回
/// revoked/transferred 才降级。日志不记录激活码原文和 token。
class EntitlementService {
  EntitlementService({
    required SettingsRepository settings,
    required SubscriptionStore store,
    ActivationApi? activationApi,
    DateTime Function()? clock,
  })  : _settings = settings,
        _store = store,
        _activationApi = activationApi,
        _clock = clock ?? DateTime.now;

  static const Duration trialDuration = Duration(days: 7);

  /// 向后台核对激活码状态的节流间隔（成功核对后）。
  static const Duration activationStatusThrottle = Duration(hours: 6);

  /// 核对失败（网络等）后的重试节流（只记内存，重启可再试）。
  static const Duration activationStatusRetryThrottle = Duration(minutes: 10);

  final SettingsRepository _settings;
  final SubscriptionStore _store;
  final ActivationApi? _activationApi;
  final DateTime Function() _clock;

  // 三路权益的原始状态分开存，_compute 时取最晚到期，
  // 避免谷歌/激活码互相覆盖。
  DateTime? _trialStart;
  SubscriptionPlan? _googlePlan;
  DateTime? _googleExpiresAt;
  SubscriptionPlan? _activationPlan;
  DateTime? _activationExpiresAt;
  bool _activationExpiredConfirmed = false;
  DateTime? _lastActivationCheckAttempt;
  int _activationCheckFailures = 0;
  RemoteConfig? _remoteConfig;
  DateTime? _lastConfigFetchAt;

  // 服务器时间锚点：后台返回 server_time 后，以它为时钟
  // 权威（锚点 + 单调流逝时间），设备时钟被调快/调慢
  // 都不影响权益判断。见 _effectiveNow。
  DateTime? _serverTimeAnchor;
  final Stopwatch _serverAnchorWatch = Stopwatch();

  EntitlementState _state = const EntitlementState();
  EntitlementState get state => _state;

  final _stateController = StreamController<EntitlementState>.broadcast();
  Stream<EntitlementState> get stateStream => _stateController.stream;

  final _noticeController = StreamController<SubscriptionNotice>.broadcast();
  Stream<SubscriptionNotice> get notices => _noticeController.stream;

  StreamSubscription<List<StorePurchase>>? _purchaseSub;
  bool _initialized = false;
  bool _restoreRequested = false;

  void _emit(EntitlementState next) {
    _state = next;
    if (!_stateController.isClosed) _stateController.add(next);
  }

  void _notice(SubscriptionNotice n) {
    if (!_noticeController.isClosed) _noticeController.add(n);
  }

  /// 记录后台服务器时间作为时钟锚点（status/config/激活
  /// 响应带 server_time 时调用）。
  void _anchorServerTime(DateTime? serverTime) {
    if (serverTime == null) return;
    _serverTimeAnchor = serverTime.toUtc();
    _serverAnchorWatch
      ..reset()
      ..start();
  }

  DateTime? get _serverNowEstimate {
    final anchor = _serverTimeAnchor;
    if (anchor == null) return null;
    return anchor.add(_serverAnchorWatch.elapsed);
  }

  /// 有效当前时间，覆盖试用与激活码到期判断：
  /// - 有服务器锚点时以服务器时间为准，并修正被调快的
  ///   max-seen 记录（时钟调快不会误锁付费用户，
  ///   调慢也不能延长试用/权益）；
  /// - 无锚点时沿用 max-seen 思路：取 max(现在, 上次见到的
  ///   最大时间)，把系统时间往回调不会让权益变长。
  Future<DateTime> _effectiveNow() async {
    final serverNow = _serverNowEstimate;
    if (serverNow != null) {
      await _settings.set(SettingKeys.subLastSeenMs,
          serverNow.millisecondsSinceEpoch.toString());
      return serverNow;
    }
    final now = _clock();
    final lastSeenMs =
        int.tryParse(await _settings.get(SettingKeys.subLastSeenMs) ?? '');
    final lastSeen = lastSeenMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(lastSeenMs);
    final effective =
        (lastSeen != null && lastSeen.isAfter(now)) ? lastSeen : now;
    await _settings.set(
        SettingKeys.subLastSeenMs, effective.millisecondsSinceEpoch.toString());
    return effective;
  }

  /// 启动初始化：读本地状态 → 算权益 → 监听购买流 → 向商店
  /// 查询商品与恢复状态。商店任何一步失败都降级，不抛异常。
  Future<EntitlementState> initialize() async {
    if (_initialized) return _state;
    _initialized = true;
    try {
      final now = await _effectiveNow();
      final developerMode =
          await _settings.get(SettingKeys.subDeveloperMode) == 'true';
      final trialStartMs =
          int.tryParse(await _settings.get(SettingKeys.subTrialStartMs) ?? '');
      final planName = await _settings.get(SettingKeys.subPlan);
      final subExpiryMs =
          int.tryParse(await _settings.get(SettingKeys.subExpiryMs) ?? '');
      final activationPlanName =
          await _settings.get(SettingKeys.subActivationPlan);
      final activationExpiryMs = int.tryParse(
          await _settings.get(SettingKeys.subActivationExpiryMs) ?? '');

      _trialStart = trialStartMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(trialStartMs);
      _googlePlan = _planOfName(planName);
      _googleExpiresAt = subExpiryMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(subExpiryMs);
      _activationPlan = _planOfName(activationPlanName);
      _activationExpiresAt = activationExpiryMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(activationExpiryMs);
      _activationExpiredConfirmed =
          await _settings.get(SettingKeys.subActivationExpiredConfirmed) ==
              'true';
      _emit(_compute(now, developerMode: developerMode));
      AppLogger.info('subscription',
          '权益加载：status=${_state.status.name}，dev=$developerMode');
    } catch (e, st) {
      // 权益读不到时按试用中处理，绝不把用户锁在外面。
      AppLogger.error('subscription', '权益加载失败，降级为试用中', e, st);
      _emit(EntitlementState(
        status: EntitlementStatus.trial,
        trialEndsAt: _clock().add(trialDuration),
        loaded: true,
      ));
    }

    // 购买流监听（购买、恢复、续费都会从这里回来）。
    try {
      _purchaseSub = _store.purchaseStream.listen(
        _onPurchases,
        onError: (Object e) => AppLogger.warn('subscription', '购买流错误（已降级）：$e'),
      );
    } catch (e) {
      AppLogger.warn('subscription', '购买流监听失败（已降级）：$e');
    }

    // 商店查询放后台，不卡启动；拿到商品/恢复结果后刷新状态。
    unawaited(_refreshFromStore());
    // 启动时节流向后台核对激活码状态（网络失败保留本地权益）。
    unawaited(refreshActivationStatus());
    // 远程配置后台拉取，失败用本地常量兜底，绝不阻塞使用。
    unawaited(refreshRemoteConfig());
    return _state;
  }

  Future<void> _refreshFromStore() async {
    try {
      final available = await _store.isAvailable();
      if (!available) {
        AppLogger.info('subscription', '商店不可用，降级为本地试用计时');
        _emit(_state.copyWith(storeAvailable: false));
        return;
      }
      final products = await _store.queryProducts();
      _emit(_state.copyWith(storeAvailable: true, products: products));
      // 启动时静默恢复一次：换机重装后权益自动回来，
      // 也顺带刷新续费后的到期时间。不弹“恢复完成”提示。
      await _store.restore();
    } catch (e) {
      AppLogger.warn('subscription', '商店刷新失败（已降级）：$e');
    }
  }

  static SubscriptionPlan? _planOfName(String? name) => switch (name) {
        'monthly' => SubscriptionPlan.monthly,
        'yearly' => SubscriptionPlan.yearly,
        _ => null,
      };

  /// 按三路原始状态算权益快照：谷歌订阅与激活码取最晚到期，
  /// 都没生效时看试用，试用也结束（或未激活）则只读。
  EntitlementState _compute(DateTime now, {bool? developerMode}) {
    final trialEndsAt = _trialStart?.add(trialDuration);
    // 生效订阅 = 谷歌 / 激活码里到期最晚的那个。
    var plan = _googlePlan;
    var expiresAt = _googleExpiresAt;
    if (_activationExpiresAt != null &&
        (expiresAt == null || _activationExpiresAt!.isAfter(expiresAt))) {
      plan = _activationPlan;
      expiresAt = _activationExpiresAt;
    }
    // 激活码宽限：本地到期后宽限期内、且后台未明确确认
    // 过期时不锁人（显示仍是真实到期日）。状态流转：
    // active →（本地到期）宽限中 →（后台确认 expired）
    // 过期只读；revoked/transferred 立即清权益不宽限。
    final inActivationGrace = _activationPlan != null &&
        _activationExpiresAt != null &&
        !_activationExpiredConfirmed &&
        !now.isAfter(_activationExpiresAt!
            .add(SubscriptionChannelConfig.activationGracePeriod));
    final EntitlementStatus status;
    if ((plan != null && expiresAt != null && expiresAt.isAfter(now)) ||
        inActivationGrace) {
      status = EntitlementStatus.subscribed;
    } else if (_trialStart == null) {
      status = EntitlementStatus.notStarted;
    } else if (trialEndsAt!.isAfter(now)) {
      status = EntitlementStatus.trial;
    } else {
      status = EntitlementStatus.expiredReadOnly;
    }
    return EntitlementState(
      status: status,
      trialEndsAt: trialEndsAt,
      plan: plan,
      subscriptionExpiresAt: expiresAt,
      activationPlan: _activationPlan,
      activationExpiresAt: _activationExpiresAt,
      remoteConfig: _remoteConfig,
      developerMode: developerMode ?? _state.developerMode,
      storeAvailable: _state.storeAvailable,
      products: _state.products,
      loaded: true,
    );
  }

  /// 手动激活 7 天免费试用：只有用户在付费墙明确点击确认时
  /// 才调用，激活当天起算。已经激活过则只刷新状态，绝不重置
  /// 开始时间（过期后也不能靠再次点击重新获得试用）。
  Future<EntitlementState> activateTrial() async {
    final existing =
        int.tryParse(await _settings.get(SettingKeys.subTrialStartMs) ?? '');
    final now = await _effectiveNow();
    if (existing == null) {
      await _settings.set(
          SettingKeys.subTrialStartMs, now.millisecondsSinceEpoch.toString());
      AppLogger.info('subscription', '用户手动激活 7 天免费试用');
    }
    _trialStart =
        existing == null ? now : DateTime.fromMillisecondsSinceEpoch(existing);
    _emit(_compute(now));
    return _state;
  }

  /// 重新计算权益（不激活试用）。应用长时间运行跨过到期点、
  /// 或测试推进时钟时用它刷新。
  Future<EntitlementState> refresh() async {
    final now = await _effectiveNow();
    _emit(_compute(now));
    return _state;
  }

  /// 发起订阅购买。商店不可用/商品未配置时提示并返回 false。
  Future<bool> buy(SubscriptionPlan plan) async {
    AppLogger.info('subscription', '发起订阅购买：plan=${plan.name}');
    if (!_state.storeAvailable) {
      // 再确认一次可用性（可能启动时商店还没就绪）。
      final available = await _store.isAvailable();
      if (!available) {
        _notice(SubscriptionNotice.storeUnavailable);
        return false;
      }
      final products = await _store.queryProducts();
      _emit(_state.copyWith(storeAvailable: true, products: products));
    }
    final product = _state.productOf(plan) ??
        StoreProduct(
          id: SubscriptionProducts.idOf(plan),
          price: _state.priceOf(plan),
        );
    final started = await _store.buy(product);
    if (!started) {
      _notice(SubscriptionNotice.storeUnavailable);
    }
    return started;
  }

  /// 手动恢复购买（付费墙/设置入口）。
  Future<void> restore() async {
    AppLogger.info('subscription', '手动恢复购买');
    if (!await _store.isAvailable()) {
      _notice(SubscriptionNotice.storeUnavailable);
      return;
    }
    _restoreRequested = true;
    await _store.restore();
    // 恢复结果从购买流回来；若商店没有回任何事件（无购买记录），
    // 稍后给“没有可恢复的订阅”提示。已有订阅则不打扰。
    unawaited(Future<void>.delayed(const Duration(seconds: 3), () {
      if (_restoreRequested &&
          _state.status != EntitlementStatus.subscribed &&
          !_state.developerMode) {
        _restoreRequested = false;
        _notice(SubscriptionNotice.restoreNone);
      }
    }));
  }

  Future<void> _onPurchases(List<StorePurchase> purchases) async {
    var granted = false;
    for (final purchase in purchases) {
      final plan = SubscriptionProducts.planOf(purchase.productId);
      if (plan == null) continue;
      switch (purchase.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          await _grantSubscription(plan, purchase);
          granted = true;
          if (purchase.pendingComplete) {
            await _store.complete(purchase);
          }
          break;
        case PurchaseStatus.pending:
          _notice(SubscriptionNotice.purchasePending);
          break;
        case PurchaseStatus.canceled:
          _notice(SubscriptionNotice.purchaseCancelled);
          break;
        case PurchaseStatus.error:
          AppLogger.warn(
              'subscription', '购买出错：${purchase.errorMessage ?? '未知'}');
          _notice(SubscriptionNotice.purchaseFailed);
          break;
      }
    }
    if (granted) {
      if (_restoreRequested) {
        _restoreRequested = false;
        _notice(SubscriptionNotice.restoreDone);
      } else {
        _notice(SubscriptionNotice.purchaseSuccess);
      }
    }
  }

  Future<void> _grantSubscription(
      SubscriptionPlan plan, StorePurchase purchase) async {
    final now = await _effectiveNow();
    final base = purchase.transactionDate ?? now;
    // 到期估算：交易时间 + 1 个月 / 1 年；若估算已过期但商店
    // 刚确认购买（如恢复的是续费后的记录），从现在起算一个周期，
    // 避免刚付完钱就被判过期。正式精确到期需服务端校验。
    var expiry = _addPeriod(base, plan);
    if (!expiry.isAfter(now)) {
      expiry = _addPeriod(now, plan);
    }
    await _settings.set(SettingKeys.subPlan, plan.name);
    await _settings.set(
        SettingKeys.subExpiryMs, expiry.millisecondsSinceEpoch.toString());
    if (purchase.purchaseId != null) {
      await _settings.set(SettingKeys.subPurchaseId, purchase.purchaseId!);
    }
    AppLogger.info('subscription',
        '订阅生效：plan=${plan.name}，expiry=${expiry.toIso8601String()}');
    _googlePlan = plan;
    _googleExpiresAt = expiry;
    _emit(_compute(now));
  }

  DateTime _addPeriod(DateTime from, SubscriptionPlan plan) {
    return switch (plan) {
      SubscriptionPlan.monthly =>
        DateTime(from.year, from.month + 1, from.day, from.hour, from.minute),
      SubscriptionPlan.yearly =>
        DateTime(from.year + 1, from.month, from.day, from.hour, from.minute),
    };
  }

  // ---- 爱发电激活码 ----

  /// 设备标识：首次生成随机 UUID 并持久化（设置表，
  /// 与其他订阅状态同一持久化方式），之后一直复用。
  /// 不采集任何硬件信息。
  Future<String> deviceId() async {
    final existing = await _settings.get(SettingKeys.subDeviceId);
    if (existing != null && existing.isNotEmpty) return existing;
    final id = generateDeviceUuid();
    await _settings.set(SettingKeys.subDeviceId, id);
    return id;
  }

  /// 输入激活码激活。码先规范化（去空白/连字符转大写）
  /// 再发后台；成功权益立即生效并持久化，失败返回明确
  /// 错误原因。日志只记方案/到期/错误码，不记码原文和 token。
  Future<ActivationResult> activateWithCode(String rawCode) =>
      _redeemCode(rawCode, transfer: false);

  /// 恢复 / 转移到本机（/api/v1/restore）：卸载重装、换机、
  /// 清数据后靠激活码或爱发电订单号恢复；码已在其他设备
  /// 使用时转移过来，原设备权益由后台作废。
  /// 输入不符合激活码格式但长度足够时按订单号发送。
  Future<ActivationResult> restoreWithCode(String rawCode) =>
      _redeemCode(rawCode, transfer: true);

  Future<ActivationResult> _redeemCode(String rawCode,
      {required bool transfer}) async {
    final api = _activationApi;
    if (api == null) {
      return const ActivationResult.failure(ActivationError.network);
    }
    final code = normalizeActivationCode(rawCode);
    final formatError = validateActivationCode(code);
    // 恢复入口容错：不符合码格式的长输入按订单号试。
    final isOrderNo =
        transfer && formatError != null && rawCode.trim().length >= 6;
    if (formatError != null && !isOrderNo) {
      return const ActivationResult.failure(ActivationError.invalidRequest);
    }
    final id = await deviceId();
    final ActivationResult result;
    try {
      result = transfer
          ? await api.restore(isOrderNo ? rawCode.trim() : code, id,
              isOrderNo: isOrderNo)
          : await api.activate(code, id);
    } catch (e) {
      AppLogger.warn('subscription', '激活码请求异常（已降级）：$e');
      return const ActivationResult.failure(ActivationError.network);
    }
    if (!result.ok) {
      AppLogger.info(
          'subscription', '激活码${transfer ? '恢复/转移' : '激活'}失败：${result.error}');
      return result;
    }
    _anchorServerTime(result.serverTime);
    await _settings.set(SettingKeys.subActivationToken, result.token!);
    await _settings.set(SettingKeys.subActivationPlan, result.plan!.name);
    await _settings.set(SettingKeys.subActivationExpiryMs,
        result.expiresAt!.millisecondsSinceEpoch.toString());
    await _settings.delete(SettingKeys.subActivationExpiredConfirmed);
    // 刚激活成功，不必马上再向后台核对状态。
    await _settings.set(SettingKeys.subActivationCheckedMs,
        _clock().millisecondsSinceEpoch.toString());
    _activationPlan = result.plan;
    _activationExpiresAt = result.expiresAt;
    _activationExpiredConfirmed = false;
    _activationCheckFailures = 0;
    AppLogger.info(
        'subscription',
        '激活码${transfer ? '恢复/转移' : '激活'}成功：plan=${result.plan!.name}，'
            'expiry=${result.expiresAt!.toIso8601String()}');
    _emit(_compute(await _effectiveNow()));
    return result;
  }

  /// 失败重试间隔：指数退避 10 分钟起翻倍，上限 6 小时。
  Duration get _activationRetryInterval {
    // 第 1 次失败后 10 分钟重试，之后每次翻倍。
    final shift = (_activationCheckFailures - 1).clamp(0, 5);
    final minutes = 10 << shift;
    final interval = Duration(minutes: minutes);
    return interval > activationStatusThrottle
        ? activationStatusThrottle
        : interval;
  }

  /// 向后台核对激活码状态（启动 / 打开订阅页时调用，节流）。
  ///
  /// 状态流转与离线策略：
  /// - 没有本地 token 直接返回；
  /// - 成功核对后 [activationStatusThrottle] 内不再请求；
  ///   失败（无网/宕机/超时/异常数据）指数退避重试，
  ///   期间以本地到期 + 宽限期为准，绝不锁付费用户；
  /// - 网络失败 / invalid_token：保留本地到期，不降级；
  /// - 后台明确返回 revoked / transferred：清本地激活码
  ///   权益降级（试用/谷歌权益不受影响），不宽限；
  /// - active：以后台方案与到期为准更新，清过期确认；
  /// - expired：以后台到期为准并标记已确认过期，宽限结束。
  Future<void> refreshActivationStatus({bool force = false}) async {
    final api = _activationApi;
    if (api == null) return;
    final token = await _settings.get(SettingKeys.subActivationToken);
    if (token == null || token.isEmpty) return;
    final now = _clock();
    if (!force) {
      final checkedMs = int.tryParse(
          await _settings.get(SettingKeys.subActivationCheckedMs) ?? '');
      if (checkedMs != null &&
          now.difference(DateTime.fromMillisecondsSinceEpoch(checkedMs)) <
              activationStatusThrottle) {
        return;
      }
      final lastAttempt = _lastActivationCheckAttempt;
      if (lastAttempt != null &&
          now.difference(lastAttempt) < _activationRetryInterval) {
        return;
      }
    }
    _lastActivationCheckAttempt = now;
    final ActivationStatusResult result;
    try {
      result = await api.status(await deviceId(), token);
    } catch (e) {
      _activationCheckFailures++;
      AppLogger.warn('subscription', '激活码状态核对异常（保留本地权益）：$e');
      return;
    }
    if (!result.ok) {
      // 网络失败或 token 不被认可：保留本地到期，绝不锁人。
      _activationCheckFailures++;
      AppLogger.info('subscription', '激活码状态核对未成功（保留本地权益）：${result.error}');
      return;
    }
    _activationCheckFailures = 0;
    _anchorServerTime(result.serverTime);
    await _settings.set(SettingKeys.subActivationCheckedMs,
        now.millisecondsSinceEpoch.toString());
    switch (result.status!) {
      case ActivationStatus.active:
      case ActivationStatus.expired:
        if (result.plan != null) {
          _activationPlan = result.plan;
          await _settings.set(SettingKeys.subActivationPlan, result.plan!.name);
        }
        if (result.expiresAt != null) {
          _activationExpiresAt = result.expiresAt;
          await _settings.set(SettingKeys.subActivationExpiryMs,
              result.expiresAt!.millisecondsSinceEpoch.toString());
        }
        _activationExpiredConfirmed = result.status == ActivationStatus.expired;
        if (_activationExpiredConfirmed) {
          await _settings.set(
              SettingKeys.subActivationExpiredConfirmed, 'true');
        } else {
          await _settings.delete(SettingKeys.subActivationExpiredConfirmed);
        }
        break;
      case ActivationStatus.revoked:
      case ActivationStatus.transferred:
        AppLogger.info('subscription', '激活码权益被后台${result.status!.name}，本地降级');
        _activationPlan = null;
        _activationExpiresAt = null;
        _activationExpiredConfirmed = false;
        await _settings.delete(SettingKeys.subActivationToken);
        await _settings.delete(SettingKeys.subActivationPlan);
        await _settings.delete(SettingKeys.subActivationExpiryMs);
        await _settings.delete(SettingKeys.subActivationExpiredConfirmed);
        break;
    }
    _emit(_compute(await _effectiveNow()));
  }

  /// 拉取远程配置（启动 / 打开订阅页时调用，6 小时节流）。
  /// 失败保留上次配置或本地常量兜底，绝不阻塞使用；
  /// 成功时顺带用 server_time 校准时钟。
  Future<void> refreshRemoteConfig({bool force = false}) async {
    final api = _activationApi;
    if (api == null) return;
    final now = _clock();
    final last = _lastConfigFetchAt;
    if (!force &&
        last != null &&
        now.difference(last) < activationStatusThrottle) {
      return;
    }
    _lastConfigFetchAt = now;
    final RemoteConfig? config;
    try {
      config = await api.fetchConfig();
    } catch (e) {
      AppLogger.warn('subscription', '远程配置拉取异常（用本地兜底）：$e');
      return;
    }
    if (config == null) return;
    _remoteConfig = config;
    _anchorServerTime(config.serverTime);
    _emit(_compute(await _effectiveNow()));
  }

  // TODO（到期前提醒预留）：激活码/试用到期前 N 天用现有
  // ReminderService 排一条本地通知提醒续费。入口预留：
  // 在 refreshActivationStatus / activateWithCode 成功后
  // 按 _activationExpiresAt 排程，文案走 AppStrings 新增
  // expiryReminder*。本版只预留，不排程，避免与每日提醒
  // 的通知 id/权限逻辑互相干扰，未经真机验证不进包。

  /// 切换开发者模式（隐藏开关，见设置页关于行长按）。
  /// 开启后权益视为已订阅，用户本人测试不会被锁在外面。
  Future<bool> toggleDeveloperMode() async {
    final next = !_state.developerMode;
    await _settings.set(SettingKeys.subDeveloperMode, next.toString());
    AppLogger.info('subscription', '开发者模式${next ? '开启' : '关闭'}');
    _emit(_state.copyWith(developerMode: next));
    return next;
  }

  void dispose() {
    _purchaseSub?.cancel();
    _stateController.close();
    _noticeController.close();
  }
}
