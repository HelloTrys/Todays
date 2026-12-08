import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/app.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/data/database/app_database.dart';

/// 应用入口。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 全面屏沉浸：内容可延伸到状态栏区域；状态栏全程透明，
  // 图标亮度由 app.dart 按当前主题继续适配。
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(AppTheme.lightOverlayStyle);
  runApp(
    ProviderScope(
      overrides: [
        // 数据库单例由应用层持有；测试可用内存数据库覆盖此 provider。
        appDatabaseProvider.overrideWithValue(AppDatabase()),
      ],
      child: const TodaysApp(),
    ),
  );
}
