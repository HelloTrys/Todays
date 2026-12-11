import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/app.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/data/database/app_database.dart';
import 'package:todays/infrastructure/logging/app_logger.dart';

/// 应用入口。
///
/// 日志系统默认自动记录：Flutter 框架错误、未捕获的异步异常、
/// 平台层错误都会写进最近 1000 条的环形日志（见 AppLogger），
/// 设置页“关于”的应用名称连点 6 次可导出。日志初始化失败
/// 也不能挡住启动，所以全部兜底吞异常。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppLogger.initialize();

  // Flutter 框架错误：先记录，再走默认的报错呈现，不改变原有行为。
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    AppLogger.error(
      'flutter',
      details.exceptionAsString(),
      details.exception,
      details.stack,
    );
    previousOnError?.call(details);
  };

  // 平台层未捕获错误（引擎回调等）：记录后返回 true 表示已处理，
  // 避免因为一个后台异常把应用打崩。
  ui.PlatformDispatcher.instance.onError = (error, stackTrace) {
    AppLogger.error('platform', '未捕获的平台错误', error, stackTrace);
    return true;
  };

  // 全面屏沉浸：内容可延伸到状态栏区域；状态栏全程透明，
  // 图标亮度由 app.dart 按当前主题继续适配。
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.lightOverlayStyle);

  runZonedGuarded(
    () {
      AppLogger.info('app', 'Todays 启动');
      runApp(
        ProviderScope(
          overrides: [
            // 数据库单例由应用层持有；测试可用内存数据库覆盖此 provider。
            appDatabaseProvider.overrideWithValue(AppDatabase()),
          ],
          child: const TodaysApp(),
        ),
      );
    },
    (error, stackTrace) {
      AppLogger.error('zone', '未捕获的异步异常', error, stackTrace);
    },
  );
}
