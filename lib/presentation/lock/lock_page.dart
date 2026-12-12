import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/core/theme/glass.dart';
import 'package:todays/infrastructure/security/app_lock.dart';
import 'package:todays/l10n/app_strings.dart';

/// 应用锁屏：启动时应用锁开启且已设 PIN 时先显示本页，验证通过才进首页。
///
/// 风格与全 App 一致（2026-12-11 重做）：不透明纯色背景、内容用
/// [PlainCard] 实色卡片、圆角 18、页面边距 20、主色只点缀在
/// 图标盒 / PIN 圆点 / 主按钮上；数字键盘是实色面按键，不用
/// BackdropFilter，避免和内容层风格脱节。
///
/// - 数字键盘输入 PIN（4~6 位），圆点数量与密码位数一致
///   （4 位 4 个、5 位 5 个），实时显示已输位数；
/// - 没有“解锁”按钮，输满位数自动验证；输错圆点变红并抖动，
///   显示“密码不对，请重试”并清空；
/// - 指纹可用时打开后自动调一次系统指纹验证，键盘左下角有
///   指纹键可随时重试；未录入 / 不支持时给出明确提示回退 PIN，
///   不再静默没反应。
class LockPage extends StatefulWidget {
  const LockPage({super.key, required this.service, required this.onUnlocked});

  final AppLockService service;
  final VoidCallback onUnlocked;

  @override
  State<LockPage> createState() => _LockPageState();
}

class _LockPageState extends State<LockPage>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  String? _error;
  bool _busy = false;

  /// 已保存 PIN 的位数，决定圆点数量与自动验证时机。
  /// null 表示还没读到，或旧版本设的 PIN 没存位数（先按 6 位
  /// 显示，输满 4 位起逐位自动校验，解锁成功后回填位数）。
  int? _pinLength;

  int get _dotCount => _pinLength ?? 6;

  /// 指纹可用性；null 表示还在检查。
  BiometricStatus? _biometricStatus;
  bool _biometricBusy = false;

  /// 输错时 PIN 圆点的抖动动画。
  late final AnimationController _shakeController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );

  @override
  void initState() {
    super.initState();
    // 首帧之后再查指纹并自动验证，确保 Activity 已在前台，
    // 系统指纹弹窗能正常调起。
    WidgetsBinding.instance.addPostFrameCallback((_) => _initBiometric());
    _loadPinLength();
  }

  Future<void> _loadPinLength() async {
    final length = await widget.service.pinLength;
    if (!mounted || length == null) return;
    setState(() => _pinLength = length);
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _initBiometric() async {
    final status = await widget.service.checkBiometric();
    if (!mounted) return;
    setState(() => _biometricStatus = status);
    if (status.isAvailable) _tryBiometric(auto: true);
  }

  /// 调指纹验证。自动尝试和手动点指纹键走同一条路，
  /// 失败 / 取消后可以再次点击重试（旧版用一次性标记挡住了重试）。
  Future<void> _tryBiometric({bool auto = false}) async {
    if (_biometricBusy || _busy) return;
    setState(() => _biometricBusy = true);
    final result = await widget.service.authenticateBiometric();
    if (!mounted) return;
    setState(() => _biometricBusy = false);
    if (result.isSuccess) {
      widget.onUnlocked();
      return;
    }
    // 自动尝试被取消时不打扰用户，直接回落到输 PIN；
    // 手动点击或明确的失败原因则给出提示。
    if (!auto || result.outcome != BiometricAuthOutcome.cancelled) {
      setState(() => _error = result.message);
    }
  }

  /// 输满位数自动验证（无解锁按钮）：对了直接进首页，
  /// 错了圆点变红抖动并清空重输。
  Future<void> _submit() async {
    if (_busy || _pin.length < 4) return;
    setState(() => _busy = true);
    final ok = await widget.service.verifyPin(_pin);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onUnlocked();
    } else {
      HapticFeedback.heavyImpact();
      _shakeController.forward(from: 0);
      setState(() {
        _error = AppStrings.of(context).wrongPin;
        _pin = '';
      });
    }
  }

  /// 旧版本 PIN 位数未知时：输满 4 位起每多一位静默校验一次，
  /// 对了直接解锁（位数随之回填）；输满 6 位仍不对才报错清空。
  Future<void> _tryLegacyVerify() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await widget.service.verifyPin(_pin);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onUnlocked();
    } else if (_pin.length >= 6) {
      HapticFeedback.heavyImpact();
      _shakeController.forward(from: 0);
      setState(() {
        _error = AppStrings.of(context).wrongPin;
        _pin = '';
      });
    }
  }

  void _press(String digit) {
    if (_busy || _pin.length >= _dotCount) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += digit;
      _error = null;
    });
    // 输满密码位数自动验证，不再需要点“解锁”按钮。
    if (_pinLength != null) {
      if (_pin.length >= _pinLength!) _submit();
    } else if (_pin.length >= 4) {
      _tryLegacyVerify();
    }
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _error = null;
    });
  }

  /// 指纹不可用时的说明文案；可用或检查中返回 null。
  String? get _biometricHint {
    final s = AppStrings.of(context);
    return switch (_biometricStatus?.availability) {
      BiometricAvailability.notEnrolled => s.fingerprintNotEnrolled,
      BiometricAvailability.notSupported => s.fingerprintUnsupported,
      BiometricAvailability.error => s.fingerprintUnavailable,
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText = theme.textTheme.bodySmall?.color;
    final biometricAvailable = _biometricStatus?.isAvailable ?? false;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.paddingPage,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 40),
                  // 图标盒：与设置页 IconBox 同一语言（主色 tint 底 +
                  // 圆角），锁屏上放大一号做视觉锚点。
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          theme.colorScheme.primary
                              .withOpacity(isDark ? 0.22 : 0.12),
                          isDark ? const Color(0xFF1C1C1E) : Colors.white,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(
                        Icons.lock_outline,
                        size: 34,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    s.lockedTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    biometricAvailable
                        ? s.unlockSubtitleFingerprint
                        : s.unlockSubtitlePin,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: secondaryText),
                  ),
                  const SizedBox(height: 32),
                  // PIN 圆点卡片：内容层实色卡片，与日记 / 设置卡片一致。
                  PlainCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.paddingCard,
                      vertical: 16,
                    ),
                    // 固定高度 + Stack：圆点在盒子正中间垂直居中，
                    // 错误文案贴盒子底部，出现时不把圆点顶偏。
                    child: SizedBox(
                      height: 72,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AnimatedBuilder(
                            animation: _shakeController,
                            builder: (context, child) {
                              final t = _shakeController.value;
                              final dx =
                                  math.sin(t * math.pi * 4) * 8 * (1 - t);
                              return Transform.translate(
                                offset: Offset(dx, 0),
                                child: child,
                              );
                            },
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(_dotCount, (i) {
                                final filled = i < _pin.length;
                                final hasError = _error != null && _pin.isEmpty;
                                return AnimatedContainer(
                                  key: ValueKey('pin-dot-$i'),
                                  duration: const Duration(milliseconds: 150),
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 7),
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: filled
                                        ? theme.colorScheme.primary
                                        : Colors.transparent,
                                    border: Border.all(
                                      color: hasError
                                          ? theme.colorScheme.error
                                          : filled
                                              ? theme.colorScheme.primary
                                              : (isDark
                                                  ? Colors.white
                                                      .withOpacity(0.28)
                                                  : Colors.black
                                                      .withOpacity(0.18)),
                                      width: 1.5,
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                          if (_error != null)
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _Keypad(
                    onDigit: _press,
                    onBackspace: _backspace,
                    onBiometric:
                        biometricAvailable ? () => _tryBiometric() : null,
                    biometricBusy: _biometricBusy,
                    enabled: !_busy,
                  ),
                  if (_biometricHint != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _biometricHint!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: secondaryText),
                    ),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 数字键盘：1~9、指纹键、0、删除键。
///
/// 按键是与 [PlainCard] 同规格的实色面（纯白 / 深色 #1C1C1E +
/// 圆角 18 + 细边框），按下有水波纹；不用玻璃模糊。
class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.onDigit,
    required this.onBackspace,
    required this.onBiometric,
    required this.biometricBusy,
    required this.enabled,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  /// null 表示指纹不可用，左下角留空。
  final VoidCallback? onBiometric;
  final bool biometricBusy;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1C1C1E) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withOpacity(0.10)
        : Colors.black.withOpacity(0.06);
    final radius = BorderRadius.circular(AppTheme.radiusCard);

    Widget key({VoidCallback? onTap, required Widget child, String? label}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Semantics(
            button: true,
            label: label,
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: borderColor),
              ),
              child: Material(
                color: surface,
                borderRadius: radius,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled ? onTap : null,
                  child: Center(child: child),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget digitKey(String digit) => key(
          onTap: () => onDigit(digit),
          label: digit,
          child: Text(
            digit,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w500,
              color: theme.textTheme.bodyLarge?.color,
            ),
          ),
        );

    return Column(
      children: [
        Row(children: [digitKey('1'), digitKey('2'), digitKey('3')]),
        Row(children: [digitKey('4'), digitKey('5'), digitKey('6')]),
        Row(children: [digitKey('7'), digitKey('8'), digitKey('9')]),
        Row(
          children: [
            if (onBiometric != null)
              key(
                onTap: biometricBusy ? null : onBiometric,
                label: s.useFingerprint,
                child: biometricBusy
                    ? SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: theme.colorScheme.primary,
                        ),
                      )
                    : Icon(
                        Icons.fingerprint,
                        size: 28,
                        color: theme.colorScheme.primary,
                      ),
              )
            else
              const Expanded(child: SizedBox()),
            digitKey('0'),
            key(
              onTap: onBackspace,
              label: s.deleteDigit,
              child: Icon(
                Icons.backspace_outlined,
                size: 24,
                color: theme.textTheme.bodyLarge?.color,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
