import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/infrastructure/subscription/activation.dart';
import 'package:todays/l10n/app_strings.dart';
import 'package:todays/presentation/agreement/agreement_page.dart';

Widget _wrap(Widget child, {Locale locale = const Locale('zh', 'CN')}) {
  return MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      AppStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
    home: child,
  );
}

void main() {
  group('远程配置解析', () {
    test('公告/版本/强制更新字段', () {
      final config = RemoteConfig.tryParse({
        'ok': true,
        'announcement': '今晚维护',
        'min_app_version': '0.2.0',
        'latest_version': '0.2.1',
        'force_update': true,
        'force_update_message': '请更新',
        'monthly_price': 6,
        'yearly_price': 60,
        'afdian_url': 'https://afdian.com/a/Cr4sh',
      })!;
      expect(config.announcement, '今晚维护');
      expect(config.minVersion, '0.2.0');
      expect(config.latestVersion, '0.2.1');
      expect(config.forceUpdate, isTrue);
      expect(config.forceUpdateMessage, '请更新');
      expect(config.monthlyPrice, '¥6');
      expect(config.yearlyPrice, '¥60');
      expect(config.forceUpdateRequired, isTrue);
    });

    test('版本比较 0.1.17 格式', () {
      expect(compareVersions('0.1.17', '0.1.17'), 0);
      expect(compareVersions('0.1.18', '0.1.17'), greaterThan(0));
      expect(compareVersions('0.2.0', '0.1.99'), greaterThan(0));
      expect(compareVersions('1.0', '0.9.9'), greaterThan(0));
      expect(compareVersions('0.1.9', '0.1.17'), lessThan(0));
    });

    test('非强制新版本提示', () {
      final config = RemoteConfig.tryParse({
        'min_app_version': '0.1.0',
        'latest_version': '99.0.0',
      })!;
      expect(config.forceUpdateRequired, isFalse);
      expect(config.hasNewVersion, isTrue);
    });

    test('公告哈希：同内容同哈希，变化不同', () {
      expect(announcementHash('公告A'), announcementHash('公告A'));
      expect(announcementHash('公告A'), isNot(announcementHash('公告B')));
    });

    test('深链解析', () {
      expect(
        parseActivationDeepLink(
            Uri.parse('todays://activate?code=TODAYS-M-ABCD-1234')),
        'TODAYSMABCD1234',
      );
      expect(parseActivationDeepLink(Uri.parse('todays://activate')), isNull);
      expect(
          parseActivationDeepLink(Uri.parse('https://example.com')), isNull);
    });
  });

  group('协议同意流程', () {
    testWidgets('首次弹协议，点协议看全文，同意回调', (tester) async {
      var agreed = false;
      await tester.pumpWidget(_wrap(AgreementPage(onAgreed: () async {
        agreed = true;
      })));
      await tester.pumpAndSettle();
      expect(find.text('用户协议与隐私政策'), findsOneWidget);
      expect(find.text('同意并继续'), findsOneWidget);
      expect(find.text('不同意'), findsOneWidget);
      await tester.tap(find.text('隐私政策'));
      await tester.pumpAndSettle();
      expect(find.textContaining('只保存在你的手机里'), findsWidgets);
      Navigator.of(tester.element(find.byType(LegalTextPage))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('同意并继续'));
      await tester.pumpAndSettle();
      expect(agreed, isTrue);
    });

    testWidgets('不同意停留协议页并提示退出', (tester) async {
      var agreed = false;
      await tester.pumpWidget(_wrap(AgreementPage(onAgreed: () async {
        agreed = true;
      })));
      await tester.pumpAndSettle();
      await tester.tap(find.text('不同意'));
      await tester.pumpAndSettle();
      expect(agreed, isFalse);
      expect(find.textContaining('无法使用'), findsOneWidget);
      expect(find.text('退出应用'), findsOneWidget);
      expect(find.text('同意并继续'), findsOneWidget);
    });

    testWidgets('隐私政策英文全文', (tester) async {
      await tester.pumpWidget(_wrap(
        Builder(
          builder: (context) {
            final s = AppStrings.of(context);
            return LegalTextPage(
                title: s.privacyPolicy, body: s.privacyPolicyBody);
          },
        ),
        locale: const Locale('en', 'US'),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.textContaining('stay on your phone'), findsWidgets);
    });
  });
}
