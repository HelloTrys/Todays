import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/application/providers/settings_providers.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/settings/settings_page.dart';

class _FakeSettingsRepository implements SettingsRepository {
  final Map<String, String> store = {};
  @override
  Future<String?> get(String key) async => store[key];
  @override
  Future<void> set(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}

void main() {
  test('中英文案齐全且日期格式按语言', () {
    expect(AppStrings.zh.settings, '设置');
    expect(AppStrings.en.settings, 'Settings');
    expect(AppStrings.zh.formatFull(DateTime(2026, 12, 6)), '2026年12月6日');
    expect(AppStrings.en.formatFull(DateTime(2026, 12, 6)), 'Dec 6, 2026');
    expect(AppStrings.zh.formatYearMonth(2026, 12), '2026年 12月');
    expect(AppStrings.en.formatYearMonth(2026, 12), 'Dec 2026');
    expect(AppStrings.en.moodName('happy'), 'Happy');
    expect(AppStrings.en.weekdayHeaders.first, 'S');
  });

  testWidgets('设置页英文显示且可切换语言', (tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = _FakeSettingsRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsRepositoryProvider.overrideWithValue(repo)],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            locale: ref.watch(localeProvider),
            localizationsDelegates: const [
              AppStrings.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
            home: const SettingsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 默认跟随系统（测试环境 en_US）→ 英文
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Language'), findsOneWidget);
    await tester.tap(find.text('Language'));
    await tester.pumpAndSettle();
    expect(find.text('简体中文'), findsOneWidget);
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsWidgets);
    expect(find.text('语言'), findsOneWidget);
    expect(repo.store['language'], 'zh');
  });
}
