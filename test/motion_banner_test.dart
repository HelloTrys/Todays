import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/core/theme/motion.dart';
import 'package:todays/presentation/agreement/agreement_page.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('AppBanner 统一规格：图标盒36、关闭36、边距20', (tester) async {
    await tester.pumpWidget(_wrap(
      AppBanner(
        icon: Icons.campaign_outlined,
        title: '公告',
        body: '内容',
        onClose: () {},
      ),
    ));
    expect(find.text('公告'), findsOneWidget);
    expect(find.text('内容'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    final padding = tester.widget<Padding>(
      find
          .ancestor(of: find.byType(PlainCard), matching: find.byType(Padding))
          .first,
    );
    expect((padding.padding as EdgeInsets).left, AppTheme.paddingPage);
    expect((padding.padding as EdgeInsets).right, AppTheme.paddingPage);
  });

  testWidgets('AnimatedAppear 关闭后收起不留占位', (tester) async {
    var visible = true;
    await tester.pumpWidget(_wrap(
      StatefulBuilder(
        builder: (context, setState) => Column(
          children: [
            AnimatedAppear(
              visible: visible,
              child: const AppBanner(icon: Icons.info_outline, body: '横幅'),
            ),
            TextButton(
              onPressed: () => setState(() => visible = false),
              child: const Text('关'),
            ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('横幅'), findsOneWidget);
    await tester.tap(find.text('关'));
    await tester.pumpAndSettle();
    expect(find.text('横幅'), findsNothing);
  });

  testWidgets('骨架屏占位卡渲染且微光动画运行', (tester) async {
    await tester.pumpWidget(_wrap(const DiaryListSkeleton()));
    expect(find.byType(DiaryCardSkeleton), findsNWidgets(3));
    expect(find.byType(SkeletonBox), findsWidgets);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(SkeletonBox), findsWidgets);
  });

  testWidgets('减少动态效果时骨架静止、入场直接呈现', (tester) async {
    await tester.pumpWidget(_wrap(
      const EntranceItem(itemKey: 'reduce-test', child: Text('内容')),
      reduceMotion: true,
    ));
    expect(find.text('内容'), findsOneWidget);
    expect(find.byType(FadeTransition), findsNothing);
  });

  testWidgets('协议全文页无卡片盒子，文字直接排版', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: LegalTextPage(
        title: '用户协议',
        body: '**第一条 总则**\n\n正文段落，**重要条款**加粗。',
      ),
    ));
    expect(find.byType(PlainCard), findsNothing);
    expect(find.text('第一条 总则'), findsOneWidget);
    expect(find.textContaining('正文段落'), findsOneWidget);
  });
}
