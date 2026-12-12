import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';

/// 订阅付费框架（2026-12-12 用户定的商业模式）：
///
/// - 纯订阅：月付 / 年付，7 天免费试用需用户手动激活；
/// - 试用过期且未订阅 → 只读模式（能看旧日记、能导出备份，
///   不能写/改/删，不能用其他写入类功能）；
/// - 不做登录系统：权益绑谷歌账号，换机重装靠商店恢复购买；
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
    this.developerMode = false,
    this.storeAvailable = false,
    this.products = const [],
    this.loaded = false,
  });

  final EntitlementStatus status;
  final DateTime? trialEndsAt;
  final SubscriptionPlan? plan;

  /// 订阅到期时间（估算，见 EntitlementService 说明）。
  final DateTime? subscriptionExpiresAt;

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
class EntitlementService {
  EntitlementService({
    required SettingsRepository settings,
    required SubscriptionStore store,
    DateTime Function()? clock,
  })  : _settings = settings,
        _store = store,
        _clock = clock ?? DateTime.now;

  static const Duration trialDuration = Duration(days: 7);

  final SettingsRepository _settings;
  final SubscriptionStore _store;
  final DateTime Function() _clock;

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

  /// 有效当前时间：防把系统时间往回调延长试用。
  Future<DateTime> _effectiveNow() async {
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

      _emit(_compute(
        now: now,
        developerMode: developerMode,
        trialStart: trialStartMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(trialStartMs),
        plan: switch (planName) {
          'monthly' => SubscriptionPlan.monthly,
          'yearly' => SubscriptionPlan.yearly,
          _ => null,
        },
        subscriptionExpiresAt: subExpiryMs == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(subExpiryMs),
        storeAvailable: false,
        products: const [],
      ));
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

  EntitlementState _compute({
    required DateTime now,
    required bool developerMode,
    required DateTime? trialStart,
    required SubscriptionPlan? plan,
    required DateTime? subscriptionExpiresAt,
    required bool storeAvailable,
    required List<StoreProduct> products,
  }) {
    final trialEndsAt = trialStart?.add(trialDuration);
    final EntitlementStatus status;
    if (plan != null &&
        subscriptionExpiresAt != null &&
        subscriptionExpiresAt.isAfter(now)) {
      status = EntitlementStatus.subscribed;
    } else if (trialStart == null) {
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
      subscriptionExpiresAt: subscriptionExpiresAt,
      developerMode: developerMode,
      storeAvailable: storeAvailable,
      products: products,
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
    final trialStart =
        existing == null ? now : DateTime.fromMillisecondsSinceEpoch(existing);
    _emit(_compute(
      now: now,
      developerMode: _state.developerMode,
      trialStart: trialStart,
      plan: _state.plan,
      subscriptionExpiresAt: _state.subscriptionExpiresAt,
      storeAvailable: _state.storeAvailable,
      products: _state.products,
    ));
    return _state;
  }

  /// 按持久化状态重新计算权益（不激活试用）。应用长时间运行
  /// 跨过试用到期点、或测试推进时钟时用它刷新。
  Future<EntitlementState> refresh() async {
    final now = await _effectiveNow();
    final trialStartMs =
        int.tryParse(await _settings.get(SettingKeys.subTrialStartMs) ?? '');
    _emit(_compute(
      now: now,
      developerMode: _state.developerMode,
      trialStart: trialStartMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(trialStartMs),
      plan: _state.plan,
      subscriptionExpiresAt: _state.subscriptionExpiresAt,
      storeAvailable: _state.storeAvailable,
      products: _state.products,
    ));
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
    final trialStartMs =
        int.tryParse(await _settings.get(SettingKeys.subTrialStartMs) ?? '');
    _emit(_compute(
      now: now,
      developerMode: _state.developerMode,
      trialStart: trialStartMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(trialStartMs),
      plan: plan,
      subscriptionExpiresAt: expiry,
      storeAvailable: _state.storeAvailable,
      products: _state.products,
    ));
  }

  DateTime _addPeriod(DateTime from, SubscriptionPlan plan) {
    return switch (plan) {
      SubscriptionPlan.monthly =>
        DateTime(from.year, from.month + 1, from.day, from.hour, from.minute),
      SubscriptionPlan.yearly =>
        DateTime(from.year + 1, from.month, from.day, from.hour, from.minute),
    };
  }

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
