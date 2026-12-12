import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';

void main() {
  testWidgets('GlassPanel 面色接近不透明，亮深都不发灰', (tester) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: GlassPanel(
              borderRadius: BorderRadius.all(Radius.circular(20)),
              child: SizedBox(width: 200, height: 100),
            ),
          ),
        ),
      );
      final containers = find
          .byType(Container)
          .evaluate()
          .map((e) => e.widget as Container)
          .where((c) => c.decoration is BoxDecoration)
          .toList();
      final panel = containers.last.decoration! as BoxDecoration;
      expect(panel.color, isNotNull);
      expect(panel.color!.alpha / 255, greaterThan(0.94));
    }
  });
}
