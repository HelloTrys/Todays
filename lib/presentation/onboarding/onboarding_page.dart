import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todays/core/theme/app_theme.dart';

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

  static const List<_OnboardingContent> _pages = [
    _OnboardingContent(
      title: '每天写一点',
      body: '在日历上写日记，一天可以写多篇，配图、加标签都可以，写下的每一天都会留在那一天。',
    ),
    _OnboardingContent(
      title: '每天记一种心情',
      body: '开心、平静、难过、焦虑……每天选一种心情，日历会用颜色记住它，翻一翻就知道这个月过得怎么样。',
    ),
    _OnboardingContent(
      title: '回头看看这一年',
      body: '年度心情图把 365 天排成一张图，心情统计告诉你哪种心情出现得最多，搜索能一下找到写过的那篇日记。',
    ),
    _OnboardingContent(
      title: '数据只在你手里',
      body: '日记默认只保存在手机本地，不上传。可以设应用锁、导出备份，还能写一封时光胶囊给未来的自己。',
    ),
  ];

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
    if (_page == _pages.length - 1) {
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
    final theme = Theme.of(context);
    final isLast = _page == _pages.length - 1;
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
                            padding:
                                const EdgeInsets.only(left: 16, right: 8),
                          ),
                          onPressed: _finish,
                          child: Text(
                            '跳过',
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
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, index) {
                  final content = _pages[index];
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
                          content.title,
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
                          content.body,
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
                _pages.length,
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
                    isLast ? '开始使用' : '下一步',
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

class _OnboardingContent {
  const _OnboardingContent({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;
}
