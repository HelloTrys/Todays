import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/home/home_page.dart';
import 'package:todays/presentation/lock/lock_page.dart';
import 'package:todays/presentation/onboarding/onboarding_page.dart';
import 'package:todays/presentation/agreement/agreement_page.dart';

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
      // 深浅色切换平滑过渡，不硬切。
      themeAnimationDuration: const Duration(milliseconds: 240),
      themeAnimationCurve: Curves.easeOutCubic,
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
  bool? _agreementAccepted;
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    // 协议同意记录：版本一致才算已同意，老用户未同意也弹一次。
    try {
      final repo = ref.read(settingsRepositoryProvider);
      _agreementAccepted = await repo.get(SettingKeys.agreementVersion) ==
          currentAgreementVersion;
    } catch (_) {
      _agreementAccepted = false;
    }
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
    if (!mounted) return;
    setState(() {
      _seenOnboarding = prefs.getBool(OnboardingPage.seenKey) ?? false;
      _lockNeeded = lockNeeded;
    });
  }

  Future<void> _onOnboardingDone() async {
    setState(() => _seenOnboarding = true);
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seenOnboarding;
    final lockNeeded = _lockNeeded;
    if (seen == null || lockNeeded == null || _agreementAccepted == null) {
      // 读标记期间只显示背景色，避免闪一下首页。
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor);
    }
    if (!_agreementAccepted!) {
      return AgreementPage(onAgreed: () async {
        final repo = ref.read(settingsRepositoryProvider);
        await repo.set(SettingKeys.agreementVersion, currentAgreementVersion);
        await repo.set(SettingKeys.agreementAcceptedAtMs,
            DateTime.now().millisecondsSinceEpoch.toString());
        if (mounted) setState(() => _agreementAccepted = true);
      });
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
    return const HomePage();
  }
}
