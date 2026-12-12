import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/application/providers/diary_providers.dart';
import 'package:todays/infrastructure/notifications/reminder_service.dart';
import 'package:todays/l10n/app_strings.dart';

/// 主题模式：system（跟随系统）/ light / dark，存 app_settings。
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
    (ref) => ThemeModeNotifier(ref));

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier(this._ref) : super(ThemeMode.system) {
    _load();
  }

  final Ref _ref;

  Future<void> _load() async {
    final repo = _ref.read(settingsRepositoryProvider);
    final value = await repo.get(SettingKeys.themeMode);
    switch (value) {
      case 'light':
        state = ThemeMode.light;
        break;
      case 'dark':
        state = ThemeMode.dark;
        break;
      default:
        state = ThemeMode.system;
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final repo = _ref.read(settingsRepositoryProvider);
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await repo.set(SettingKeys.themeMode, value);
  }
}

/// 每周起始日：0=周日，1=周一。
final weekStartDayProvider = StateNotifierProvider<WeekStartNotifier, int>(
    (ref) => WeekStartNotifier(ref));

class WeekStartNotifier extends StateNotifier<int> {
  WeekStartNotifier(this._ref) : super(0) {
    _load();
  }

  final Ref _ref;

  Future<void> _load() async {
    final repo = _ref.read(settingsRepositoryProvider);
    final value = await repo.get(SettingKeys.weekStartDay);
    state = int.tryParse(value ?? '') ?? 0;
  }

  Future<void> setDay(int day) async {
    state = day;
    final repo = _ref.read(settingsRepositoryProvider);
    await repo.set(SettingKeys.weekStartDay, day.toString());
  }
}

/// 界面语言：null=跟随系统，Locale('zh') / Locale('en') 为手动选择。
/// 选择存 app_settings，切换后 MaterialApp.locale 立即生效；
/// 同时同步 AppStrings.current，让通知/指纹弹窗等非 Widget 层
/// 文案也跟上，并顺手用新语言重排每日提醒。
final localeProvider = StateNotifierProvider<LocaleNotifier, Locale?>(
    (ref) => LocaleNotifier(ref));

class LocaleNotifier extends StateNotifier<Locale?> {
  LocaleNotifier(this._ref) : super(null) {
    _load();
  }

  final Ref _ref;

  Future<void> _load() async {
    final repo = _ref.read(settingsRepositoryProvider);
    final value = await repo.get(SettingKeys.language);
    state = _parse(value);
    _syncCurrent();
  }

  static Locale? _parse(String? value) => switch (value) {
        'zh' => const Locale('zh', 'CN'),
        'en' => const Locale('en', 'US'),
        _ => null,
      };

  void _syncCurrent() {
    final locale = state ?? WidgetsBinding.instance.platformDispatcher.locale;
    AppStrings.current = AppStrings.forLocale(locale);
  }

  /// [value]：'system' | 'zh' | 'en'。
  Future<void> setLanguage(String value) async {
    state = _parse(value);
    _syncCurrent();
    final repo = _ref.read(settingsRepositoryProvider);
    await repo.set(SettingKeys.language, value);
    // 已开启每日提醒时用新语言文案重排（失败不影响切换本身）。
    try {
      if (await repo.get(SettingKeys.reminderEnabled) == 'true') {
        await ReminderService.ensureScheduled(
          enabled: true,
          time: await repo.get(SettingKeys.reminderTime) ?? '20:00',
          text: await repo.get(SettingKeys.reminderText) ?? '',
        );
      }
    } catch (_) {}
  }
}
