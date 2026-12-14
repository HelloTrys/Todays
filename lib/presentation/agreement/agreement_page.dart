import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/l10n/app_strings.dart';

/// 当前协议版本：协议有重大变更时递增，老用户升级后会
/// 重新弹同意流程（RootGate 按此版本比对持久化记录）。
const String currentAgreementVersion = '2';

/// 协议全文页：用户协议 / 隐私政策共用。**加粗** 标记
/// 重要条款，逐段渲染；边距 20 与全站一致。
class LegalTextPage extends StatelessWidget {
  const LegalTextPage({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(title),
        flexibleSpace: NavGlassBackground(scrolled: ValueNotifier(true)),
      ),
      // 全文直接排在页面背景上，不套卡片盒子：边距 20 与
      // 全站一致，标题层级与段落间距承担结构。
      body: ListView(
        padding: AppTheme.pagePadding(context),
        children: [
          for (final para in body.split('\n\n')) ...[
            _richParagraph(context, para),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }

  Widget _richParagraph(BuildContext context, String text) {
    final trimmed = text.trim();
    // 章节标题段（整段加粗或以「第X条/一、」开头且较短）：
    // 用标题字号与上间距拉开层级，不靠盒子分隔。
    final isHeading = (trimmed.startsWith('**') &&
            trimmed.endsWith('**') &&
            trimmed.length < 60) ||
        (trimmed.length < 40 &&
            RegExp(r'^(第[一二三四五六七八九十0-9]+[条章节]|[一二三四五六七八九十]+、)')
                .hasMatch(trimmed));
    if (isHeading) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          trimmed.replaceAll('**', ''),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      );
    }
    final base = Theme.of(context).textTheme.bodyMedium?.copyWith(
          height: 1.7,
          fontSize: 15,
        );
    final spans = <TextSpan>[];
    final parts = text.split('**');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      spans.add(TextSpan(
        text: parts[i],
        style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null,
      ));
    }
    return Text.rich(TextSpan(children: spans), style: base);
  }
}

/// 首次启动协议同意页：同意后才进入引导/主页；不同意
/// 停留本页并提示无法使用，可退出应用。
class AgreementPage extends StatefulWidget {
  const AgreementPage({super.key, required this.onAgreed});

  final Future<void> Function() onAgreed;

  @override
  State<AgreementPage> createState() => _AgreementPageState();
}

class _AgreementPageState extends State<AgreementPage> {
  bool _disagreed = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppTheme.paddingPage),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(Icons.description_outlined,
                          size: 36, color: theme.colorScheme.primary),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(s.agreementTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: 16),
                  Text(s.agreementIntro,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.6)),
                  const SizedBox(height: 20),
                  // 协议入口直接排在背景上，不套卡片盒子。
                  _linkRow(context, s.userAgreement, s.userAgreementBody),
                  const Divider(height: 1, indent: 34),
                  _linkRow(context, s.privacyPolicy, s.privacyPolicyBody),
                  if (_disagreed) ...[
                    const SizedBox(height: 16),
                    Text(s.disagreeHint,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            await widget.onAgreed();
                          },
                    child: Text(s.agreeContinue),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => setState(() => _disagreed = true),
                    child: Text(s.disagree),
                  ),
                  if (_disagreed) ...[
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => SystemNavigator.pop(),
                      child: Text(s.exitApp),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _linkRow(BuildContext context, String title, String body) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => pushPage(context, LegalTextPage(title: title, body: body)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 16),
        child: Row(
          children: [
            Icon(Icons.article_outlined,
                size: AppTheme.iconGlyphSize, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w500))),
            Icon(Icons.chevron_right,
                size: 20, color: theme.textTheme.bodySmall?.color),
          ],
        ),
      ),
    );
  }
}
