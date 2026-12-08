import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/theme/app_theme.dart';

/// 首次启动引导：4 页横向滑动，介绍 Todays 是干什么的。
///
/// 完成后把标记写入 SharedPreferences，下次启动不再显示。
/// 插画全部用 Flutter 自绘（图标 + 色块 + 渐变），不联网加载图片。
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
      illustration: _DiaryIllustration(),
      title: '每天写一点',
      body: '在日历上写日记，一天可以写多篇，配图、加标签都可以，\n写下的每一天都会留在那一天。',
    ),
    _OnboardingContent(
      illustration: _MoodIllustration(),
      title: '每天记一种心情',
      body: '开心、平静、难过、焦虑……每天选一种心情，\n日历会用颜色记住它，翻一翻就知道这个月过得怎么样。',
    ),
    _OnboardingContent(
      illustration: _YearIllustration(),
      title: '回头看看这一年',
      body: '年度心情图把 365 天排成一张图，心情统计告诉你\n哪种心情出现得最多，搜索能一下找到写过的那篇日记。',
    ),
    _OnboardingContent(
      illustration: _PrivacyIllustration(),
      title: '数据只在你手里',
      body: '日记默认只保存在手机本地，不上传。\n可以设应用锁、导出备份，还能写一封时光胶囊给未来的自己。',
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
            // 顶部：跳过入口（最后一页不显示）。
            Align(
              alignment: Alignment.centerRight,
              child: isLast
                  ? const SizedBox(height: 48)
                  : TextButton(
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
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, index) {
                  final content = _pages[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.paddingPage),
                    child: Column(
                      children: [
                        const SizedBox(height: 8),
                        // 插画区。
                        Expanded(child: Center(child: content.illustration)),
                        Text(
                          content.title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          content.body,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.7,
                            color: theme.textTheme.bodySmall?.color,
                          ),
                        ),
                        const SizedBox(height: 32),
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
            // 下一步 / 开始使用。
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.paddingPage),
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
    required this.illustration,
    required this.title,
    required this.body,
  });

  final Widget illustration;
  final String title;
  final String body;
}

/// 插画共用的柔和底色圆：浅色主题淡蓝，深色主题深灰蓝。
Widget _illustrationBackdrop(BuildContext context, Widget child) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  return Container(
    width: 280,
    height: 260,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? const [Color(0xFF1E2A44), Color(0xFF16202F)]
            : const [Color(0xFFE8F0FE), Color(0xFFF2F2F7)],
      ),
      borderRadius: BorderRadius.circular(32),
    ),
    child: Center(child: child),
  );
}

/// 第 1 页插画：迷你日历卡 + 右下角的笔。
class _DiaryIllustration extends StatelessWidget {
  const _DiaryIllustration();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final muted = theme.colorScheme.surfaceContainerHighest;
    // 28 个日期格：少数几天带心情色，其中一天是今天（主色 + 对勾）。
    const moods = Moods.presets;
    return _illustrationBackdrop(
      context,
      Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 200,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.calendar_month,
                        size: 18, color: theme.colorScheme.primary),
                    const SizedBox(width: 6),
                    Text(
                      '12 月',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 5,
                    crossAxisSpacing: 5,
                  ),
                  itemCount: 28,
                  itemBuilder: (context, i) {
                    if (i == 14) {
                      return Container(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Icon(Icons.check,
                            size: 13, color: Colors.white),
                      );
                    }
                    final colored = {3: 0, 9: 1, 18: 3, 22: 6};
                    final moodIndex = colored[i];
                    return Container(
                      decoration: BoxDecoration(
                        color: moodIndex == null
                            ? muted
                            : moods[moodIndex].color.withOpacity(0.85),
                        borderRadius: BorderRadius.circular(5),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Positioned(
            right: -10,
            bottom: -12,
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.primary.withOpacity(0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(Icons.edit, color: Colors.white, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}

/// 第 2 页插画：一排心情圆点，中间一个笑脸最大。
class _MoodIllustration extends StatelessWidget {
  const _MoodIllustration();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const moods = Moods.presets;
    const shown = [0, 1, 3, 4, 6]; // 开心 平静 难过 焦虑 期待
    return _illustrationBackdrop(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              color: moods[0].color,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.sentiment_very_satisfied,
              size: 52,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final i in shown)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: moods[i].color,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(moods[i].icon,
                        size: 22, color: Colors.white),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '今天的心情是「开心」',
            style: TextStyle(
              fontSize: 14,
              color: theme.textTheme.bodySmall?.color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 第 3 页插画：年度心情图小矩阵 + 柱状条。
class _YearIllustration extends StatelessWidget {
  const _YearIllustration();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const moods = Moods.presets;
    // 固定排布的矩阵色块（示意，非真实数据）。
    const layout = [0, 1, 0, 3, 1, 6, 0, 1, 4, 0, 3, 1, 0, 6, 1, 0, 3, 1, 0, 1,
      6, 0, 1, 3, 0, 1, 0, 4, 1, 0, 6, 0, 1, 3, 0, 1, 0, 1, 3, 6, 0, 1];
    const bars = [0.45, 0.8, 0.6, 1.0, 0.35];
    return _illustrationBackdrop(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 200,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                mainAxisSpacing: 5,
                crossAxisSpacing: 5,
              ),
              itemCount: layout.length,
              itemBuilder: (context, i) => Container(
                decoration: BoxDecoration(
                  color: moods[layout[i]].color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < bars.length; i++)
                Container(
                  width: 22,
                  height: 56 * bars[i] + 8,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: moods[[0, 1, 3, 6, 4][i]].color,
                    borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(6)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 第 4 页插画：锁 + 本地 / 备份 / 时光胶囊小标签。
class _PrivacyIllustration extends StatelessWidget {
  const _PrivacyIllustration();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _illustrationBackdrop(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_rounded,
                size: 44, color: Colors.white),
          ),
          const SizedBox(height: 24),
          const Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              _PrivacyChip(icon: Icons.phone_iphone, label: '只存本地'),
              _PrivacyChip(icon: Icons.backup_outlined, label: '导出备份'),
              _PrivacyChip(icon: Icons.mail_outline, label: '时光胶囊'),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrivacyChip extends StatelessWidget {
  const _PrivacyChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  fontSize: 13, color: theme.colorScheme.onSurface)),
        ],
      ),
    );
  }
}
