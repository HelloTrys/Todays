import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/app.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/data/database/app_database.dart';

/// 应用入口。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
