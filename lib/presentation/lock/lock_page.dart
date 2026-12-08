import 'package:flutter/material.dart';
import 'package:todays/core/theme/app_theme.dart';
import 'package:todays/infrastructure/security/app_lock.dart';

/// 应用锁屏：启动时应用锁开启且已设 PIN 时先显示本页，验证通过才进首页。
///
/// - 数字键盘输入 PIN（4~6 位），圆点实时显示已输位数；
/// - 输错显示“密码不对，请重试”并清空；
/// - 支持生物识别的设备显示指纹/面容按钮，点按后调系统生物识别；
/// - 打开后自动尝试一次生物识别（用户点取消则回落到输 PIN）。
class LockPage extends StatefulWidget {
  const LockPage({super.key, required this.service, required this.onUnlocked});

  final AppLockService service;
  final VoidCallback onUnlocked;

  @override
  State<LockPage> createState() => _LockPageState();
}

class _LockPageState extends State<LockPage> {
  String _pin = '';
  String? _error;
  bool _busy = false;
  bool _canBiometric = false;
  bool _biometricTried = false;

  @override
  void initState() {
    super.initState();
    _initBiometric();
  }

  Future<void> _initBiometric() async {
    final can = await widget.service.canUseBiometric;
    if (!mounted) return;
    setState(() => _canBiometric = can);
    if (can) _tryBiometric();
  }

  Future<void> _tryBiometric() async {
    if (_biometricTried || _busy) return;
    _biometricTried = true;
    final ok = await widget.service.authenticateBiometric();
    if (!mounted) return;
    if (ok) widget.onUnlocked();
  }

  Future<void> _submit() async {
    if (_busy || _pin.length < 4) return;
    setState(() => _busy = true);
    final ok = await widget.service.verifyPin(_pin);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = '密码不对，请重试';
        _pin = '';
      });
    }
  }

  void _press(String digit) {
    if (_busy || _pin.length >= 6) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    // 6 位输满自动提交；4~5 位由下面的“解锁”按钮提交。
    if (_pin.length >= 6) _submit();
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      // 内容包一层滚动：小屏/横屏时不溢出（之前固定 Spacer 在
      // 800×600 视口下底部溢出 28px，测试复现）。
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              children: [
                const SizedBox(height: 48),
                Icon(
                  Icons.lock_outline,
                  size: 44,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 24),
                Text(
                  'Todays 已锁定',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: theme.textTheme.titleLarge?.color,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '输入应用密码解锁',
                  style: TextStyle(
                    fontSize: 15,
                    color: theme.textTheme.bodySmall?.color,
                  ),
                ),
                const SizedBox(height: 32),
                // PIN 圆点。
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(6, (i) {
                    final filled = i < _pin.length;
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 7),
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.primary.withOpacity(0.2),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 20,
                  child: _error == null
                      ? null
                      : Text(
                          _error!,
                          style: TextStyle(
                            fontSize: 14,
                            color: theme.colorScheme.error,
                          ),
                        ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    onPressed:
                        (_pin.length >= 4 && !_busy) ? _submit : null,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusButton),
                      ),
                    ),
                    child: const Text('解锁',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                ),
                const SizedBox(height: 32),
                // 数字键盘。
                _Keypad(
                  onDigit: _press,
                  onBackspace: _backspace,
                  enabled: !_busy,
                ),
                if (_canBiometric) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _tryBiometric,
                    icon: const Icon(Icons.fingerprint, size: 20),
                    label: const Text('使用生物识别解锁'),
                  ),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 数字键盘：1~9、0、删除键，圆角大按钮。
class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.onDigit,
    required this.onBackspace,
    required this.enabled,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    Widget key(String label, {VoidCallback? onTap, Widget? child}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            height: 64,
            child: FilledButton.tonal(
              onPressed: enabled ? onTap : null,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.circular(AppTheme.radiusButton),
                ),
              ),
              child: child ??
                  Text(
                    label,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w500),
                  ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(children: [
          key('1', onTap: () => onDigit('1')),
          key('2', onTap: () => onDigit('2')),
          key('3', onTap: () => onDigit('3')),
        ]),
        Row(children: [
          key('4', onTap: () => onDigit('4')),
          key('5', onTap: () => onDigit('5')),
          key('6', onTap: () => onDigit('6')),
        ]),
        Row(children: [
          key('7', onTap: () => onDigit('7')),
          key('8', onTap: () => onDigit('8')),
          key('9', onTap: () => onDigit('9')),
        ]),
        Row(children: [
          const Expanded(child: SizedBox()),
          key('0', onTap: () => onDigit('0')),
          key(
            '',
            onTap: onBackspace,
            child: const Icon(Icons.backspace_outlined, size: 24),
          ),
        ]),
      ],
    );
  }
}
