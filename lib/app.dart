import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/presentation/home/home_page.dart';
import 'package:todays/presentation/onboarding/onboarding_page.dart';

/// 应用根组件：主题（浅色默认 / 深色 / 跟随系统）与首页。
class TodaysApp extends ConsumerWidget {
  const TodaysApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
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
          // 全 App 背景渐变包在导航栈外层；脚手架底色透明，渐变透出来，
          // 所有玻璃表面都浮在这一层渐变之上。
          child: Container(
            decoration: BoxDecoration(
              gradient: AppTheme.scaffoldGradient(brightness),
            ),
            child: child!,
          ),
        );
      },
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: const [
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
class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  bool? _seenOnboarding;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _seenOnboarding = prefs.getBool(OnboardingPage.seenKey) ?? false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final seen = _seenOnboarding;
    if (seen == null) {
      // 读标记期间只显示背景色，避免闪一下首页。
      return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor);
    }
    if (!seen) {
      return OnboardingPage(
        onDone: () => setState(() => _seenOnboarding = true),
      );
    }
    return const HomePage();
  }
}
