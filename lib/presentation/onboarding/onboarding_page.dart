import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/l10n/app_strings.dart';

/// 首次启动引导：4 页横向滑动，介绍 Todays 是干什么的。
///
/// 完成后把标记写入 SharedPreferences，下次启动不再显示。
/// 这一版不要任何图案：只靠排版出美感——大标题 + 副文案 +
/// 充足留白，亮色 / 深色主题下都好看。
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onDone});

  final VoidCallback onDone;

  /// 已完成引导的标记键。
  static const String seenKey = 'onboarding_done';

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(OnboardingPage.seenKey, true);
    widget.onDone();
  }

  void _next() {
    if (_page == AppStrings.of(context).onboardingPages.length - 1) {
      _finish();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final pages = s.onboardingPages;
    final theme = Theme.of(context);
    final isLast = _page == pages.length - 1;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // 顶部：跳过入口（最后一页不显示）。整行定高 48：之前最后一页
            // 用 SizedBox(height: 48) 占位、前面几页是按钮实际高度，两边
            // 高度不一致时翻到最后一页正文会上下跳一下。
            // 「跳过」文字右缘落在 28 基线上，与正文右缘对齐：外边距 20 +
            // 按钮右内边距 8（默认是 16，文字会落在 36）。
            SizedBox(
              height: 48,
              child: Align(
                alignment: Alignment.centerRight,
                child: isLast
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(right: 20),
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.only(left: 16, right: 8),
                          ),
                          onPressed: _finish,
                          child: Text(
                            s.skip,
                            style: TextStyle(
                              color: theme.textTheme.bodySmall?.color,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, index) {
                  final content = pages[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Spacer(flex: 2),
                        // 页码眉标 + 短横线，定住整页的视觉起点。
                        Row(
                          children: [
                            Text(
                              '0${index + 1}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '/ 04',
                              style: TextStyle(
                                fontSize: 15,
                                letterSpacing: 2,
                                color: theme.textTheme.bodySmall?.color,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: 32,
                          height: 4,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 28),
                        // 大标题。
                        Text(
                          content.$1,
                          style: TextStyle(
                            fontSize: 36,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: theme.textTheme.titleLarge?.color,
                          ),
                        ),
                        const SizedBox(height: 24),
                        // 说明文字：放大、行距放宽。
                        Text(
                          content.$2,
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.9,
                            color: theme.textTheme.bodySmall?.color,
                          ),
                        ),
                        const Spacer(flex: 3),
                      ],
                    ),
                  );
                },
              ),
            ),
            // 页面指示点。
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                pages.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _page ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: i == _page
                        ? theme.colorScheme.primary
                        : theme.colorScheme.primary.withOpacity(0.25),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            // 下一步 / 开始使用：与正文同宽（左右 28）。
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppTheme.radiusButton),
                    ),
                  ),
                  child: Text(
                    isLast ? s.startUsing : s.next,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
