import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/entitlement_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/infrastructure/subscription/entitlement.dart';
import 'package:todays/presentation/home/home_page.dart';
import 'package:todays/presentation/lock/lock_page.dart';
import 'package:todays/presentation/onboarding/onboarding_page.dart';
import 'package:todays/presentation/subscription/paywall_page.dart';

/// 应用根组件：主题（浅色默认 / 深色 / 跟随系统）与首页。
class TodaysApp extends ConsumerWidget {
  const TodaysApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    return MaterialApp(
      title: 'Todays',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      // 状态栏样式跟随当前主题：亮色主题深色图标，深色主题浅色图标。
      // AnnotatedRegion 包住整个导航栈，切换页面、弹窗、键盘弹出时
      // 状态栏样式都不会变。
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: brightness == Brightness.dark
              ? AppTheme.darkOverlayStyle
              : AppTheme.lightOverlayStyle,
          // 背景是不透明纯色（见 AppTheme.scaffoldBackgroundColor），
          // 不再包一层渐变：上一版渐变是给玻璃透底用的，重做后已删。
          child: child!,
        );
      },
      locale: locale, // null = 跟随系统
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
      home: const _RootGate(),
    );
  }
}

/// 启动入口：首次启动先展示开机引导，做完引导再进首页。
/// 应用锁开启且已设 PIN 时，引导（或首页）之前先过锁屏——之前版本
/// 只在设置里存了开关和 PIN，从没在启动时真正拦截，等于没锁。
class _RootGate extends ConsumerStatefulWidget {
  const _RootGate();

  @override
  ConsumerState<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends ConsumerState<_RootGate> {
  bool? _seenOnboarding;
  bool? _lockNeeded;
  bool _unlocked = false;

  /// 试用介绍付费墙是否已展示过（首次启动引导后展示一次）。
  bool _paywallIntroSeen = true;

  /// 本次启动是否已选择只读进入（过期拦截页点“只读进入”后放行，
  /// 下次打开仍先到付费墙）。
  bool _enteredReadOnly = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    // 应用锁：开关开着且已设 PIN 才需要锁屏。
    bool lockNeeded = false;
    try {
      final service = AppLockService(ref.read(settingsRepositoryProvider));
      lockNeeded = await service.isEnabled && await service.hasPin;
    } catch (_) {
      // 锁状态读不到时不锁，不让异常把启动卡住。
      lockNeeded = false;
    }
    // 每日提醒：开关开着就重新排一次（同 id 1001，幂等）。
    // 应用被系统/小米杀掉或强制停止后 AlarmManager 的闹钟会被
    // 清掉，排程只在设置页拨开关时调一次是不够的；启动时重排
    // 才能把提醒补回来。静默执行，不弹权限框、不卡启动。
    try {
      final repo = ref.read(settingsRepositoryProvider);
      final reminderOn = await repo.get(SettingKeys.reminderEnabled) == 'true';
      AppLogger.info('app', '启动检查每日提醒：enabled=$reminderOn');
      if (reminderOn) {
        final time = await repo.get(SettingKeys.reminderTime) ?? '20:00';
        final text = await repo.get(SettingKeys.reminderText) ?? '';
        await ReminderService.ensureScheduled(
          enabled: true,
          time: time,
          text: text,
        );
      }
    } catch (e, st) {
      // 提醒重排失败不影响进首页。
      AppLogger.error('app', '启动重排每日提醒失败（已吞）', e, st);
    }
    // 订阅权益：加载试用/订阅状态；引导已完成的用户（包括升级
    // 上来的老用户）从现在开始 7 天试用。商店查询在后台进行，
    // 不卡启动；权益加载失败内部已降级为试用中，不锁人。
    try {
      final notifier = ref.read(entitlementProvider.notifier);
      await notifier.initialize();
      final seen = prefs.getBool(OnboardingPage.seenKey) ?? false;
      if (seen) {
        await notifier.ensureTrialStarted();
      }
      final repo = ref.read(settingsRepositoryProvider);
      _paywallIntroSeen =
          await repo.get(SettingKeys.subPaywallIntroSeen) == 'true';
    } catch (e, st) {
      AppLogger.error('app', '订阅权益初始化失败（已降级）', e, st);
      _paywallIntroSeen = true;
    }
    if (!mounted) return;
    setState(() {
      _seenOnboarding = prefs.getBool(OnboardingPage.seenKey) ?? false;
      _lockNeeded = lockNeeded;
    });
  }

  Future<void> _onOnboardingDone() async {
    setState(() => _seenOnboarding = true);
    // 引导完成 → 开始 7 天试用 → 付费墙说明试用（只展示一次）。
    try {
      await ref.read(entitlementProvider.notifier).ensureTrialStarted();
    } catch (_) {}
    if (!mounted || _paywallIntroSeen) return;
    _paywallIntroSeen = true;
    try {
      await ref
          .read(settingsRepositoryProvider)
          .set(SettingKeys.subPaywallIntroSeen, 'true');
    } catch (_) {}
    if (mounted) await showPaywall(context);
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seenOnboarding;
    final lockNeeded = _lockNeeded;
    if (seen == null || lockNeeded == null) {
      // 读标记期间只显示背景色，避免闪一下首页。
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor);
    }
    if (!seen) {
      return OnboardingPage(onDone: _onOnboardingDone);
    }
    if (lockNeeded && !_unlocked) {
      return LockPage(
        service: AppLockService(ref.read(settingsRepositoryProvider)),
        onUnlocked: () => setState(() => _unlocked = true),
      );
    }
    // 订阅权益门：试用介绍付费墙只展示一次（升级上来的老用户
    // 也在这里补展示）；试用过期且未订阅时先到付费墙，
    // 可选择只读进入。开发者模式/已订阅/试用中直接进首页。
    final entitlement = ref.watch(entitlementProvider);
    if (entitlement.loaded && !_paywallIntroSeen) {
      _paywallIntroSeen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await ref
              .read(settingsRepositoryProvider)
              .set(SettingKeys.subPaywallIntroSeen, 'true');
        } catch (_) {}
        if (context.mounted) await showPaywall(context);
      });
    }
    if (entitlement.status == EntitlementStatus.expiredReadOnly &&
        !entitlement.developerMode &&
        !_enteredReadOnly) {
      return PaywallPage(
        gate: true,
        // 拦截页本身就是根页面：订阅成功由购买流刷新状态后
        // 这里自动切到首页；点“只读进入”走 onReadOnlyEnter。
        onReadOnlyEnter: () => setState(() => _enteredReadOnly = true),
      );
    }
    return const HomePage();
  }
}
