import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// 应用文案本地化（简体中文 / English）。
///
/// 轻量手写方案：每种语言一个 [AppStrings] 实例，字段即文案，
/// 带参数的文案用方法。加新语言时照着 [AppStrings.zh] 再写一个
/// 实例，并在 [AppStrings.delegate] 与 app.dart 的 supportedLocales
/// 里登记即可，不需要代码生成，CI 可直接构建。
///
/// 取文案：`AppStrings.of(context)`；没有 delegate 的场景
/// （如旧测试直接 pump 页面）回退中文，保持原有行为。
/// 非 Widget 层（通知、指纹弹窗）用 [AppStrings.current]，
/// 由 app.dart 在语言确定/切换时同步更新。
class AppStrings {
  const AppStrings._(this.locale, this._v);

  final Locale locale;
  final Map<String, String> _v;

  bool get isZh => locale.languageCode == 'zh';
  String get _intlLocale => isZh ? 'zh_CN' : 'en_US';

  String _s(String key) => _v[key] ?? _zh._v[key] ?? key;

  static const AppStrings zh = AppStrings._(Locale('zh', 'CN'), _zhMap);
  static const AppStrings en = AppStrings._(Locale('en', 'US'), _enMap);
  static const AppStrings _zh = zh;

  /// 非 Widget 层当前文案（通知默认文案、指纹弹窗等）。
  static AppStrings current = zh;

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ?? zh;

  static AppStrings forLocale(Locale locale) =>
      locale.languageCode == 'zh' ? zh : en;

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  // ---- 通用 ----
  String get cancel => _s('cancel');
  String get confirm => _s('confirm');
  String get delete => _s('delete');
  String get edit => _s('edit');
  String get close => _s('close');
  String get save => _s('save');
  String get search => _s('search');
  String get settings => _s('settings');
  String get goSettings => _s('goSettings');
  String get goEnable => _s('goEnable');
  String get enabled => _s('enabled');
  String get untitled => _s('untitled');
  String loadFailed(Object e) => _s('loadFailed').replaceAll('{e}', '$e');
  String moodLoadFailed(Object e) =>
      _s('moodLoadFailed').replaceAll('{e}', '$e');
  String tagLoadFailed(Object e) => _s('tagLoadFailed').replaceAll('{e}', '$e');
  String saveFailed(Object e) => _s('saveFailed').replaceAll('{e}', '$e');

  // ---- 日期 ----
  /// 「2026年12月6日」/ “Dec 6, 2026”
  String formatFull(DateTime d) => isZh
      ? '${d.year}年${d.month}月${d.day}日'
      : DateFormat('MMM d, yyyy', _intlLocale).format(d);

  /// 「12月6日」/ “Dec 6”
  String formatShort(DateTime d) => isZh
      ? '${d.month}月${d.day}日'
      : DateFormat('MMM d', _intlLocale).format(d);

  /// 「2026年 12月」/ “Dec 2026”
  String formatYearMonth(int year, int month) => isZh
      ? '$year年 $month月'
      : DateFormat('MMM yyyy', _intlLocale).format(DateTime(year, month));

  /// 「2026年12月」/ “December 2026”（年月选择器标题）
  String formatYearMonthLong(int year, int month) => isZh
      ? '$year年$month月'
      : DateFormat('MMMM yyyy', _intlLocale).format(DateTime(year, month));

  String monthLabel(int month) => isZh
      ? '$month月'
      : DateFormat('MMM', _intlLocale).format(DateTime(2026, month));

  String weekdayName(DateTime d) => isZh
      ? const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][d.weekday - 1]
      : DateFormat('EEEE', _intlLocale).format(d);

  /// 日历表头单字星期，index 0=周日 … 6=周六。
  List<String> get weekdayHeaders => isZh
      ? const ['日', '一', '二', '三', '四', '五', '六']
      : const ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  String hourLabel(int h) => isZh ? '$h 时' : '$h';
  String minuteLabel(int m) =>
      isZh ? '${m.toString().padLeft(2, '0')} 分' : m.toString().padLeft(2, '0');

  // ---- 心情 ----
  String moodName(String id) => _s('mood_$id');

  // ---- 首页 ----
  String get backToToday => _s('backToToday');
  String get writeDiary => _s('writeDiary');
  String diaryCount(int n) => _s('diaryCount').replaceAll('{n}', '$n');
  String get noDiaryToday => _s('noDiaryToday');

  // ---- 年月选择器 ----
  String get pickYearMonth => _s('pickYearMonth');
  String get year => _s('year');
  String get month => _s('month');
  String get manualInput => _s('manualInput');
  String get yearHint => _s('yearHint');
  String get manualInputHint => _s('manualInputHint');
  String get yearMonthRangeError => _s('yearMonthRangeError');

  // ---- 编辑 / 详情 ----
  String get writeSomethingFirst => _s('writeSomethingFirst');
  String get discardEditTitle => _s('discardEditTitle');
  String get discardEditBody => _s('discardEditBody');
  String get keepWriting => _s('keepWriting');
  String get discard => _s('discard');
  String get editDiary => _s('editDiary');
  String get todayMood => _s('todayMood');
  String get titleHint => _s('titleHint');
  String get bodyHint => _s('bodyHint');
  String get tags => _s('tags');
  String get customTag => _s('customTag');
  String get images => _s('images');
  String get pickFromAlbum => _s('pickFromAlbum');
  String get newTag => _s('newTag');
  String get tagName => _s('tagName');
  String get deleteDiaryTitle => _s('deleteDiaryTitle');
  String get deleteDiaryBody => _s('deleteDiaryBody');
  String get diaryNotFound => _s('diaryNotFound');
  String createdUpdated(String created, String updated) => _s('createdUpdated')
      .replaceAll('{created}', created)
      .replaceAll('{updated}', updated);

  // ---- 搜索 ----
  String get searchHint => _s('searchHint');
  String get startDate => _s('startDate');
  String get endDate => _s('endDate');
  String get searchPrompt => _s('searchPrompt');
  String get searchNoResult => _s('searchNoResult');

  // ---- 统计 ----
  String get moodStats => _s('moodStats');
  String statsLoadFailed(Object e) =>
      _s('statsLoadFailed').replaceAll('{e}', '$e');
  String yearMoodDistribution(int year) =>
      _s('yearMoodDistribution').replaceAll('{year}', '$year');
  String daysCount(int n) => _s('daysCount').replaceAll('{n}', '$n');
  String get annualMoodMap => _s('annualMoodMap');
  String get annualMoodMapHint => _s('annualMoodMapHint');
  String get streak => _s('streak');
  String get totalEntries => _s('totalEntries');
  String entriesCount(int n) => _s('entriesCount').replaceAll('{n}', '$n');
  String get topMood => _s('topMood');

  // ---- 时光胶囊 ----
  String get capsule => _s('capsule');
  String get writeLetter => _s('writeLetter');
  String get writeLetterFab => _s('writeLetterFab');
  String get letterTitleOptional => _s('letterTitleOptional');
  String get letterBodyHint => _s('letterBodyHint');
  String get openDate => _s('openDate');
  String get seal => _s('seal');
  String capsuleNotYet(String date) =>
      _s('capsuleNotYet').replaceAll('{date}', date);
  String get letterToFuture => _s('letterToFuture');
  String get putAway => _s('putAway');
  String get capsuleEmpty => _s('capsuleEmpty');
  String capsuleOpenDate(String date) =>
      _s('capsuleOpenDate').replaceAll('{date}', date);
  String get capsuleReady => _s('capsuleReady');
  String get read => _s('read');
  String get deleteLetterTitle => _s('deleteLetterTitle');

  // ---- 新手引导 ----
  String get skip => _s('skip');
  String get next => _s('next');
  String get startUsing => _s('startUsing');
  List<(String, String)> get onboardingPages => [
        (_s('ob1Title'), _s('ob1Body')),
        (_s('ob2Title'), _s('ob2Body')),
        (_s('ob3Title'), _s('ob3Body')),
        (_s('ob4Title'), _s('ob4Body')),
      ];

  // ---- 锁屏 / 指纹 ----
  String get wrongPin => _s('wrongPin');
  String get fingerprintNotEnrolled => _s('fingerprintNotEnrolled');
  String get fingerprintUnsupported => _s('fingerprintUnsupported');
  String get fingerprintUnavailable => _s('fingerprintUnavailable');
  String get lockedTitle => _s('lockedTitle');
  String get unlockSubtitleFingerprint => _s('unlockSubtitleFingerprint');
  String get unlockSubtitlePin => _s('unlockSubtitlePin');
  String get useFingerprint => _s('useFingerprint');
  String get deleteDigit => _s('deleteDigit');
  // 指纹系统弹窗文案
  String get fpReason => _s('fpReason');
  String get fpTitle => _s('fpTitle');
  String get fpHint => _s('fpHint');
  String get fpNotRecognized => _s('fpNotRecognized');
  String get fpSuccess => _s('fpSuccess');
  String get fpRequiredTitle => _s('fpRequiredTitle');
  String get fpDeviceCredTitle => _s('fpDeviceCredTitle');
  String get fpDeviceCredDesc => _s('fpDeviceCredDesc');
  String get fpGoSettingsDesc => _s('fpGoSettingsDesc');
  String get usePassword => _s('usePassword');
  String get biometricSetupDesc => _s('biometricSetupDesc');
  String get biometricLockedOut => _s('biometricLockedOut');
  String get fingerprintLockedOut => _s('fingerprintLockedOut');
  String get fingerprintFailed => _s('fingerprintFailed');
  String get fingerprintNotPassed => _s('fingerprintNotPassed');
  String get pluginUninstalledMsg => _s('pluginUninstalledMsg');

  // ---- 设置 ----
  String get appearance => _s('appearance');
  String get theme => _s('theme');
  String get themeSubtitle => _s('themeSubtitle');
  String get language => _s('language');
  String get languageSubtitle => _s('languageSubtitle');
  String get followSystem => _s('followSystem');
  String get light => _s('light');
  String get dark => _s('dark');
  String get weekStartDay => _s('weekStartDay');
  String get weekStartSubtitle => _s('weekStartSubtitle');
  String get monday => _s('monday');
  String get sunday => _s('sunday');
  String get records => _s('records');
  String get searchDiary => _s('searchDiary');
  String get searchDiarySubtitle => _s('searchDiarySubtitle');
  String get moodStatsEntry => _s('moodStatsEntry');
  String get moodStatsSubtitle => _s('moodStatsSubtitle');
  String get capsuleSubtitle => _s('capsuleSubtitle');
  String get reminderAndPrivacy => _s('reminderAndPrivacy');
  String get data => _s('data');
  String get exportBackup => _s('exportBackup');
  String get exportBackupSubtitle => _s('exportBackupSubtitle');
  String get restoreBackup => _s('restoreBackup');
  String get restoreBackupSubtitle => _s('restoreBackupSubtitle');
  String restoredCount(int n) => _s('restoredCount').replaceAll('{n}', '$n');
  String restoreFailed(Object e) => _s('restoreFailed').replaceAll('{e}', '$e');
  String get extensions => _s('extensions');
  String get pluginManager => _s('pluginManager');
  String get pluginManagerSubtitle => _s('pluginManagerSubtitle');
  String get about => _s('about');
  String aboutVersion(String v) => _s('aboutVersion').replaceAll('{v}', v);
  String get contactUs => _s('contactUs');
  String get contactUsSubtitle => _s('contactUsSubtitle');
  String get contactEmailSubject => _s('contactEmailSubject');
  String get openMailFailed => _s('openMailFailed');
  String get viewMore => _s('viewMore');
  String get viewMoreSubtitle => _s('viewMoreSubtitle');
  String get openLinkFailed => _s('openLinkFailed');
  String get reminderTime => _s('reminderTime');
  String get reminderTimeSubtitle => _s('reminderTimeSubtitle');
  String get dailyReminderOffSubtitle => _s('dailyReminderOffSubtitle');
  String get dailyReminder => _s('dailyReminder');
  String dailyReminderSubtitle(String time) =>
      _s('dailyReminderSubtitle').replaceAll('{time}', time);
  String get turnedOff => _s('turnedOff');
  String get exactAlarm => _s('exactAlarm');
  String get exactAlarmOn => _s('exactAlarmOn');
  String get exactAlarmOff => _s('exactAlarmOff');
  String get exactAlarmOpenFailed => _s('exactAlarmOpenFailed');
  String get batteryOptimization => _s('batteryOptimization');
  String get batteryExempt => _s('batteryExempt');
  String get batteryNotExempt => _s('batteryNotExempt');
  String get batteryOpenFailed => _s('batteryOpenFailed');
  String get exactAlarmRescheduled => _s('exactAlarmRescheduled');
  String get notificationPermissionOff => _s('notificationPermissionOff');
  String get reminderScheduleFailed => _s('reminderScheduleFailed');
  String get customNotification => _s('customNotification');
  String get customNotificationSubtitle => _s('customNotificationSubtitle');
  String get customNotificationSheetSubtitle =>
      _s('customNotificationSheetSubtitle');
  String get notifTitleOptional => _s('notifTitleOptional');
  String get notifTitleHint => _s('notifTitleHint');
  String get notifBody => _s('notifBody');
  String get notifBodyHint => _s('notifBodyHint');
  String get sendNow => _s('sendNow');
  String get sendScheduled => _s('sendScheduled');
  String get notificationTime => _s('notificationTime');
  String get sending => _s('sending');
  String get sendNotification => _s('sendNotification');
  String get writeNotifContentFirst => _s('writeNotifContentFirst');
  String get customNotifScheduledNow => _s('customNotifScheduledNow');
  String customNotifScheduledAt(String when) =>
      _s('customNotifScheduledAt').replaceAll('{when}', when);
  String get today => _s('today');
  String get tomorrow => _s('tomorrow');
  String get notifPermissionOffShort => _s('notifPermissionOffShort');
  String get notifSendFailed => _s('notifSendFailed');
  String get setAppPin => _s('setAppPin');
  String get pinLengthHint => _s('pinLengthHint');
  String get appLockSetupFailed => _s('appLockSetupFailed');
  String get appLockEnabled => _s('appLockEnabled');
  String get disableAppLockTitle => _s('disableAppLockTitle');
  String get disableAppLockBody => _s('disableAppLockBody');
  String get disable => _s('disable');
  String get disableFailed => _s('disableFailed');
  String get appLock => _s('appLock');
  String get appLockSubtitle => _s('appLockSubtitle');
  String logExportTapMore(int n) =>
      _s('logExportTapMore').replaceAll('{n}', '$n');
  String get openingLogExport => _s('openingLogExport');
  String get logSaved => _s('logSaved');
  String get logExportCancelled => _s('logExportCancelled');
  String get logExportFailed => _s('logExportFailed');

  // ---- 通知默认文案 ----
  String get reminderChannelName => _s('reminderChannelName');
  String get reminderChannelDesc => _s('reminderChannelDesc');
  String get reminderDefaultBody => _s('reminderDefaultBody');

  // ---- 插件 ----
  String pluginInstalled(String name) =>
      _s('pluginInstalled').replaceAll('{name}', name);
  String importFailed(Object e) => _s('importFailed').replaceAll('{e}', '$e');
  String installPlugin(String name) =>
      _s('installPlugin').replaceAll('{name}', name);
  String pluginVersion(String v) => _s('pluginVersion').replaceAll('{v}', v);
  String get pluginPermissionsIntro => _s('pluginPermissionsIntro');
  String get pluginNoPermissions => _s('pluginNoPermissions');
  String get install => _s('install');
  String get pluginRunFailed => _s('pluginRunFailed');
  String get pluginRunDone => _s('pluginRunDone');
  String get pluginRun => _s('pluginRun');
  String pluginRunning(String n) => _s('pluginRunning').replaceAll('{name}', n);
  String get pluginNoneEnabled => _s('pluginNoneEnabled');
  String pluginDisabledHint(String n) =>
      _s('pluginDisabledHint').replaceAll('{name}', n);
  String pluginVersionLine(String v) =>
      _s('pluginVersionLine').replaceAll('{v}', v);
  String pluginAuthorLine(String a) =>
      _s('pluginAuthorLine').replaceAll('{a}', a);
  String get pluginPermissionsRevoke => _s('pluginPermissionsRevoke');
  String get pluginRunLog => _s('pluginRunLog');
  String get pluginNotRunYet => _s('pluginNotRunYet');
  String get pluginLastResult => _s('pluginLastResult');
  String get pluginEmpty => _s('pluginEmpty');
  String uninstallPlugin(String name) =>
      _s('uninstallPlugin').replaceAll('{name}', name);
  String get uninstallPluginBody => _s('uninstallPluginBody');
  String get uninstall => _s('uninstall');
  String get runEnabledPlugins => _s('runEnabledPlugins');
  String get importPlugin => _s('importPlugin');
  String get pluginNetworkConfirmTitle => _s('pluginNetworkConfirmTitle');
  String pluginNetworkConfirmBody(String name, String host) =>
      _s('pluginNetworkConfirmBody')
          .replaceAll('{name}', name)
          .replaceAll('{host}', host);
  String get pluginNetworkAllow => _s('pluginNetworkAllow');
  String get pluginAllowedHosts => _s('pluginAllowedHosts');
  String get pluginNoAllowedHosts => _s('pluginNoAllowedHosts');
  String get pluginConfig => _s('pluginConfig');
  String get pluginConfigHint => _s('pluginConfigHint');
  String get pluginConfigEndpoint => _s('pluginConfigEndpoint');
  String get pluginConfigApiKey => _s('pluginConfigApiKey');
  String get pluginConfigModel => _s('pluginConfigModel');
  String get pluginConfigSaved => _s('pluginConfigSaved');
  String get pluginConfigSaving => _s('pluginConfigSaving');
  String pluginConfigSaveFailed(String e) =>
      _s('pluginConfigSaveFailed').replaceAll('{error}', e);
  String permissionName(String id) => _s('perm_${id}_name');
  String permissionDesc(String id) => _s('perm_${id}_desc');
  String get backupShareText => _s('backupShareText');
  String get markdownExportTitle => _s('markdownExportTitle');
  String markdownTags(String tags) =>
      _s('markdownTags').replaceAll('{tags}', tags);
  String get notBackupFile => _s('notBackupFile');
  String get moodInUseCannotDelete => _s('moodInUseCannotDelete');
  String get pluginRunLogDone => _s('pluginRunLogDone');
  String pluginRunLogError(Object e) =>
      _s('pluginRunLogError').replaceAll('{e}', '$e');
  String pluginApiFailed(Object e) =>
      _s('pluginApiFailed').replaceAll('{e}', '$e');

  // ---- 订阅付费 ----
  String get subscription => _s('subscription');
  String get subscriptionSection => _s('subscriptionSection');
  String get trialNotActivatedSubtitle => _s('trialNotActivatedSubtitle');
  String get paywallSubtitleNotStarted => _s('paywallSubtitleNotStarted');
  String get trialActivated => _s('trialActivated');
  String get trialNotActivatedBanner => _s('trialNotActivatedBanner');
  String get goActivate => _s('goActivate');
  String get confirmSubscribe => _s('confirmSubscribe');
  String get planTrial => _s('planTrial');
  String get trialFreePrice => _s('trialFreePrice');
  String get trialCardNote => _s('trialCardNote');
  String get trialEndedBadge => _s('trialEndedBadge');
  String get planYearlyNoteAfdian => _s('planYearlyNoteAfdian');
  String get planMonthlyNoteAfdian => _s('planMonthlyNoteAfdian');
  String get planYearlyNotePlay => _s('planYearlyNotePlay');
  String get planMonthlyNotePlay => _s('planMonthlyNotePlay');
  String get subscriptionTermsAfdian => _s('subscriptionTermsAfdian');
  String get enterActivationCode => _s('enterActivationCode');
  String get activationCodeHint => _s('activationCodeHint');
  String get activateCode => _s('activateCode');
  String get buyOnAfdian => _s('buyOnAfdian');
  String get enterCodeSubtitle => _s('enterCodeSubtitle');
  String get restoreSubtitleAfdian => _s('restoreSubtitleAfdian');
  String get restoreSubtitlePlay => _s('restoreSubtitlePlay');
  String get transferToThisDevice => _s('transferToThisDevice');
  String activationSuccess(String date) =>
      _s('activationSuccess').replaceAll('{date}', date);
  String get codeInvalidFormat => _s('codeInvalidFormat');
  String get codeEmpty => _s('codeEmpty');
  String get codeTooShort => _s('codeTooShort');
  String get codeTooLong => _s('codeTooLong');
  String get codeInvalidChars => _s('codeInvalidChars');
  String get activationCodeHelp => _s('activationCodeHelp');
  String get restoreOrTransfer => _s('restoreOrTransfer');
  String updateRequired(String version) =>
      _s('updateRequired').replaceAll('{version}', version);
  String get codeNotFound => _s('codeNotFound');
  String get codeUsedOtherDevice => _s('codeUsedOtherDevice');
  String get codeRevoked => _s('codeRevoked');
  String get codeRateLimited => _s('codeRateLimited');
  String get codeExpired => _s('codeExpired');
  String get orderNotFound => _s('orderNotFound');
  String get transferLimit => _s('transferLimit');
  String get transferCooldown => _s('transferCooldown');
  String get codeWrongApp => _s('codeWrongApp');
  String get appUnavailable => _s('appUnavailable');
  String get codeServerError => _s('codeServerError');
  String get codeNetworkError => _s('codeNetworkError');
  String get codeUnknownError => _s('codeUnknownError');
  String get paywallTitle => _s('paywallTitle');
  String get paywallSubtitleTrial => _s('paywallSubtitleTrial');
  String trialDaysLeft(int n) => _s('trialDaysLeft').replaceAll('{n}', '$n');
  String get trialEndedSubtitle => _s('trialEndedSubtitle');
  String get subscribedSubtitle => _s('subscribedSubtitle');
  String subscriptionExpiresOn(String date) =>
      _s('subscriptionExpiresOn').replaceAll('{date}', date);
  String get developerModeOn => _s('developerModeOn');
  String get developerModeEnabled => _s('developerModeEnabled');
  String get developerModeDisabled => _s('developerModeDisabled');
  String get planMonthly => _s('planMonthly');
  String get planYearly => _s('planYearly');
  String pricePerMonth(String price) =>
      _s('pricePerMonth').replaceAll('{price}', price);
  String pricePerYear(String price) =>
      _s('pricePerYear').replaceAll('{price}', price);
  String get yearlyBadge => _s('yearlyBadge');
  String get subscribeNow => _s('subscribeNow');
  String get startTrial => _s('startTrial');
  String get restorePurchase => _s('restorePurchase');
  String get subscriptionTerms => _s('subscriptionTerms');
  String get paywallFeatureWrite => _s('paywallFeatureWrite');
  String get paywallFeatureMood => _s('paywallFeatureMood');
  String get paywallFeatureExtras => _s('paywallFeatureExtras');
  String get paywallFeatureLocal => _s('paywallFeatureLocal');
  String get purchaseSuccess => _s('purchaseSuccess');
  String get purchaseCancelled => _s('purchaseCancelled');
  String get purchaseFailed => _s('purchaseFailed');
  String get purchasePending => _s('purchasePending');
  String get restoreDone => _s('restoreDone');
  String get restoreNone => _s('restoreNone');
  String get storeUnavailable => _s('storeUnavailable');
  String get readOnlyBanner => _s('readOnlyBanner');
  String trialEndingBanner(int n) =>
      _s('trialEndingBanner').replaceAll('{n}', '$n');
  String get viewSubscription => _s('viewSubscription');
  String subscriptionEndingBanner(int n) =>
      _s('subscriptionEndingBanner').replaceAll('{n}', '$n');
  String get subscriptionExpiredBanner => _s('subscriptionExpiredBanner');
  String get renewNow => _s('renewNow');
  String get announcement => _s('announcement');
  String get forceUpdateTitle => _s('forceUpdateTitle');
  String get forceUpdateDefault => _s('forceUpdateDefault');
  String get updateNow => _s('updateNow');
  String get exportFirst => _s('exportFirst');
  String newVersionAvailable(String v) =>
      _s('newVersionAvailable').replaceAll('{v}', v);
  String get privacyPolicy => _s('privacyPolicy');
  String get privacyPolicySubtitle => _s('privacyPolicySubtitle');
  String get privacyPolicyBody => _s('privacyPolicyBody');
  String get userAgreement => _s('userAgreement');
  String get userAgreementBody => _s('userAgreementBody');
  String get agreeContinue => _s('agreeContinue');
  String get disagree => _s('disagree');
  String get agreementTitle => _s('agreementTitle');
  String get agreementIntro => _s('agreementIntro');
  String get disagreeHint => _s('disagreeHint');
  String get exitApp => _s('exitApp');
  String get readOnlyLocked => _s('readOnlyLocked');
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'zh' || locale.languageCode == 'en';

  @override
  Future<AppStrings> load(Locale locale) async {
    final strings = AppStrings.forLocale(locale);
    AppStrings.current = strings;
    return strings;
  }

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

const Map<String, String> _zhMap = {
  'cancel': '取消',
  'confirm': '确定',
  'delete': '删除',
  'edit': '编辑',
  'close': '关闭',
  'save': '保存',
  'search': '搜索',
  'settings': '设置',
  'goSettings': '去设置',
  'goEnable': '去开启',
  'enabled': '已开启',
  'untitled': '（无标题）',
  'loadFailed': '读取失败：{e}',
  'moodLoadFailed': '心情加载失败：{e}',
  'tagLoadFailed': '标签加载失败：{e}',
  'saveFailed': '保存失败：{e}',
  'mood_happy': '开心',
  'mood_calm': '平静',
  'mood_neutral': '普通',
  'mood_sad': '难过',
  'mood_anxious': '焦虑',
  'mood_angry': '生气',
  'mood_excited': '期待',
  'mood_tired': '疲惫',
  'backToToday': '回到今天',
  'writeDiary': '写日记',
  'diaryCount': '{n} 篇日记',
  'noDiaryToday': '今天还没有留下文字，写下此刻的想法吧。',
  'pickYearMonth': '选择年月',
  'year': '年份',
  'month': '月份',
  'manualInput': '手动输入',
  'yearHint': '如 2026',
  'manualInputHint': '也可直接输入年份和月份，点确定跳转',
  'yearMonthRangeError': '年份填 1900~2100，月份填 1~12',
  'writeSomethingFirst': '写点什么再保存吧',
  'discardEditTitle': '放弃编辑？',
  'discardEditBody': '未保存的内容将丢失（草稿已自动保存，可下次继续）。',
  'keepWriting': '继续写',
  'discard': '放弃',
  'editDiary': '编辑日记',
  'todayMood': '今天的心情',
  'titleHint': '给今天起个标题',
  'bodyHint': '写下此刻的想法…',
  'tags': '标签',
  'customTag': '+ 自定义',
  'images': '图片',
  'pickFromAlbum': '从相册选择',
  'newTag': '新建标签',
  'tagName': '标签名',
  'deleteDiaryTitle': '删除这篇日记？',
  'deleteDiaryBody': '只删除这一篇，当天其他日记和心情不受影响。',
  'diaryNotFound': '这篇日记不存在或已被删除',
  'createdUpdated': '创建于 {created}　更新于 {updated}',
  'searchHint': '搜标题或正文…',
  'startDate': '开始日期',
  'endDate': '结束日期',
  'searchPrompt': '输入关键词或选好条件后点搜索',
  'searchNoResult': '没有找到相关日记',
  'moodStats': '心情统计',
  'statsLoadFailed': '统计加载失败：{e}',
  'yearMoodDistribution': '{year} 年心情分布',
  'daysCount': '{n} 天',
  'annualMoodMap': '年度心情图',
  'annualMoodMapHint': '点击任意一天可回到首页查看当日日记',
  'streak': '连续记录',
  'totalEntries': '日记总数',
  'entriesCount': '{n} 篇',
  'topMood': '最常心情',
  'capsule': '时光胶囊',
  'writeLetter': '写一封给未来的信',
  'writeLetterFab': '写一封信',
  'letterTitleOptional': '标题（可选）',
  'letterBodyHint': '想对未来的自己说…',
  'openDate': '开启日期',
  'seal': '封存',
  'capsuleNotYet': '还没到开启日期（{date}），再等等吧',
  'letterToFuture': '给未来的信',
  'putAway': '收好',
  'capsuleEmpty': '还没有时光胶囊。\n写一封信给未来的自己吧。',
  'capsuleOpenDate': '开启日期：{date}',
  'capsuleReady': '可以开启了',
  'read': '已读',
  'deleteLetterTitle': '删除这封信？',
  'skip': '跳过',
  'next': '下一步',
  'startUsing': '开始使用',
  'ob1Title': '每天写一点',
  'ob1Body': '在日历上写日记，一天可以写多篇，配图、加标签都可以，写下的每一天都会留在那一天。',
  'ob2Title': '每天记一种心情',
  'ob2Body': '开心、平静、难过、焦虑……每天选一种心情，日历会用颜色记住它，翻一翻就知道这个月过得怎么样。',
  'ob3Title': '回头看看这一年',
  'ob3Body': '年度心情图把 365 天排成一张图，心情统计告诉你哪种心情出现得最多，搜索能一下找到写过的那篇日记。',
  'ob4Title': '数据只在你手里',
  'ob4Body': '日记默认只保存在手机本地，不上传。可以设应用锁、导出备份，还能写一封时光胶囊给未来的自己。',
  'wrongPin': '密码不对，请重试',
  'fingerprintNotEnrolled': '这台设备还没有录入指纹，请使用密码解锁',
  'fingerprintUnsupported': '这台设备不支持指纹解锁，请使用密码解锁',
  'fingerprintUnavailable': '指纹解锁暂不可用，请使用密码解锁',
  'lockedTitle': 'Todays 已锁定',
  'unlockSubtitleFingerprint': '输入密码，或使用指纹解锁',
  'unlockSubtitlePin': '输入应用密码解锁',
  'useFingerprint': '使用指纹解锁',
  'deleteDigit': '删除',
  'fpReason': '使用指纹解锁 Todays',
  'fpTitle': '指纹解锁',
  'fpHint': '请验证指纹',
  'fpNotRecognized': '指纹未识别，请重试',
  'fpSuccess': '验证成功',
  'fpRequiredTitle': '需要先录入指纹',
  'fpDeviceCredTitle': '需要先设置锁屏密码',
  'fpDeviceCredDesc': '请先在系统设置里设置锁屏密码',
  'fpGoSettingsDesc': '这台设备还没有录入指纹，请到系统设置里录入指纹',
  'usePassword': '使用密码',
  'biometricSetupDesc': '这台设备还没有设置生物识别，请到系统设置里开启',
  'biometricLockedOut': '生物识别已被锁定，请先锁定再解锁屏幕后重试',
  'fingerprintLockedOut': '指纹尝试次数过多，已被系统暂时锁定，请使用密码解锁',
  'fingerprintFailed': '指纹验证调用失败，请使用密码解锁',
  'fingerprintNotPassed': '指纹验证未通过，可重试或输入密码',
  'pluginUninstalledMsg': '已删除插件源码、权限记录与插件专属存储数据；你的日记与心情数据不受影响。',
  'appearance': '外观',
  'theme': '主题',
  'themeSubtitle': '选择浅色、深色或跟随系统',
  'language': '语言',
  'languageSubtitle': '选择界面显示语言',
  'followSystem': '跟随系统',
  'light': '浅色',
  'dark': '深色',
  'weekStartDay': '每周起始日',
  'weekStartSubtitle': '设置日历每周的开始日',
  'monday': '周一',
  'sunday': '周日',
  'records': '记录',
  'searchDiary': '搜索日记',
  'searchDiarySubtitle': '按关键词和日期查找日记',
  'moodStatsEntry': '心情统计与年度心情图',
  'moodStatsSubtitle': '查看心情分布和年度变化',
  'capsuleSubtitle': '写一封给未来自己的信',
  'reminderAndPrivacy': '隐私',
  'data': '数据',
  'exportBackup': '导出备份（JSON）',
  'exportBackupSubtitle': '含日记、心情与标签，可分享保存',
  'restoreBackup': '从备份恢复',
  'restoreBackupSubtitle': '选择 JSON 备份，重复内容自动跳过',
  'restoredCount': '已恢复 {n} 篇日记',
  'restoreFailed': '恢复失败：{e}',
  'extensions': '扩展',
  'pluginManager': '插件管理',
  'pluginManagerSubtitle': '导入、启用、卸载 JavaScript 插件',
  'about': '关于',
  'aboutVersion': '版本 {v} · 数据只保存在本地',
  'contactUs': '联系我们',
  'contactUsSubtitle': '通过邮件向我们反馈问题',
  'contactEmailSubject': 'Todays 反馈',
  'openMailFailed': '没有找到可用的邮件应用',
  'viewMore': '查看更多',
  'viewMoreSubtitle': '打开官网了解更多',
  'openLinkFailed': '无法打开链接，请检查网络后重试',
  'reminderTime': '提醒时间',
  'reminderTimeSubtitle': '选择每天收到提醒的时间',
  'dailyReminderOffSubtitle': '已关闭，开启后每天提醒写日记',
  'dailyReminder': '每日提醒',
  'dailyReminderSubtitle': '每天 {time} 提醒你写日记',
  'turnedOff': '已关闭',
  'exactAlarm': '精确闹钟',
  'exactAlarmOn': '已开启，提醒准时到达',
  'exactAlarmOff': '未开启，提醒可能延迟',
  'exactAlarmOpenFailed': '无法打开精确闹钟设置，请到系统设置里手动开启',
  'batteryOptimization': '电池优化',
  'batteryExempt': '已豁免，后台提醒更可靠',
  'batteryNotExempt': '未豁免，提醒可能延迟',
  'batteryOpenFailed': '无法打开电池优化设置，请到系统设置里手动开启',
  'exactAlarmRescheduled': '精确闹钟已开启，每日提醒已准时安排',
  'notificationPermissionOff': '通知权限未开启，提醒弹不出来，请去设置里打开',
  'reminderScheduleFailed': '提醒排程失败，请重试（若反复失败请重启 App）',
  'customNotification': '自定义通知',
  'customNotificationSubtitle': '写一段文字，立即或定时发通知',
  'customNotificationSheetSubtitle': '把你写的内容做成通知发出来',
  'notifTitleOptional': '标题（可选）',
  'notifTitleHint': '不填则显示 Todays',
  'notifBody': '通知内容',
  'notifBodyHint': '写下想提醒自己的话',
  'sendNow': '立即发送',
  'sendScheduled': '定时发送',
  'notificationTime': '通知时间',
  'sending': '发送中…',
  'sendNotification': '发送通知',
  'writeNotifContentFirst': '请先写通知内容',
  'customNotifScheduledNow': '自定义通知已安排，3 秒后留意通知',
  'customNotifScheduledAt': '自定义通知已安排，将于 {when} 发送',
  'today': '今天',
  'tomorrow': '明天',
  'notifPermissionOffShort': '通知权限未开启，请去系统设置里打开',
  'notifSendFailed': '通知发送失败，请重试',
  'setAppPin': '设置应用密码',
  'pinLengthHint': '4-6 位数字',
  'appLockSetupFailed': '应用锁设置失败，请重试',
  'appLockEnabled': '应用锁已开启',
  'disableAppLockTitle': '关闭应用锁？',
  'disableAppLockBody': '关闭后打开 App 不再需要密码或生物识别。',
  'disable': '关闭',
  'disableFailed': '关闭失败，请重试',
  'appLock': '应用锁',
  'appLockSubtitle': '打开 App 时需要密码或生物识别',
  'logExportTapMore': '再点 {n} 次导出日志',
  'openingLogExport': '正在打开日志导出…',
  'logSaved': '日志已保存',
  'logExportCancelled': '已取消保存日志',
  'logExportFailed': '日志保存失败，请重试',
  'reminderChannelName': '每日记录提醒',
  'reminderChannelDesc': '每天提醒你写日记',
  'reminderDefaultBody': '今天过得怎么样？写下此刻的想法吧。',
  'pluginInstalled': '已安装插件：{name}',
  'importFailed': '导入失败：{e}',
  'installPlugin': '安装插件：{name}',
  'pluginVersion': '版本 {v}',
  'pluginPermissionsIntro': '插件申请以下权限（可取消勾选）：',
  'pluginNoPermissions': '该插件不申请任何权限。',
  'install': '安装',
  'pluginRunFailed': '插件运行失败，见运行日志',
  'pluginRunDone': '插件运行完成',
  'pluginRun': '运行插件',
  'pluginRunning': '正在运行「{name}」，请稍候…',
  'pluginNoneEnabled': '没有已启用的插件，先打开插件右侧开关',
  'pluginDisabledHint': '「{name}」未启用，先打开右侧开关再运行',
  'pluginVersionLine': '版本：{v}',
  'pluginAuthorLine': '作者：{a}',
  'pluginPermissionsRevoke': '权限（可随时撤销）：',
  'pluginRunLog': '运行日志：',
  'pluginNotRunYet': '尚未运行',
  'pluginLastResult': '上次运行结果：',
  'pluginEmpty':
      '还没有安装插件。\n点右下角 + 导入 .js 插件文件。\n\n示例插件 MoodStatistics.js 在项目 assets/plugins/ 中。',
  'uninstallPlugin': '卸载 {name}？',
  'uninstallPluginBody': '将删除插件源码、权限记录与插件专属存储数据；你的日记与心情数据不受影响。',
  'uninstall': '卸载',
  'runEnabledPlugins': '运行已启用的插件',
  'importPlugin': '导入插件',
  'perm_diaryRead_name': '读取日记',
  'perm_diaryRead_desc': '允许插件读取你的日记内容',
  'perm_diaryCreate_name': '创建日记',
  'perm_diaryCreate_desc': '允许插件为你创建日记',
  'perm_diaryUpdate_name': '修改日记',
  'perm_diaryUpdate_desc': '允许插件修改你的日记',
  'perm_diaryDelete_name': '删除日记',
  'perm_diaryDelete_desc': '允许插件请求删除日记，每次删除都需你确认',
  'perm_moodRead_name': '读取心情',
  'perm_moodRead_desc': '允许插件读取你的心情记录',
  'perm_moodWrite_name': '修改心情',
  'perm_moodWrite_desc': '允许插件修改你的每日心情',
  'perm_uiWidgets_name': '界面扩展',
  'perm_uiWidgets_desc': '允许插件在首页注册小组件与工具入口',
  'perm_notifications_name': '本地提醒',
  'perm_notifications_desc': '允许插件为你创建本地提醒',
  'perm_storage_name': '插件存储',
  'perm_storage_desc': '允许插件保存自己的数据，与其他插件隔离',
  'perm_network_name': '联网',
  'perm_network_desc': '允许插件通过 https 访问你确认过的域名（默认关）',
  'pluginNetworkConfirmTitle': '允许插件联网？',
  'pluginNetworkConfirmBody':
      '插件「{name}」想访问域名 {host}。允许后，该插件今后访问此域名不再询问；你可在插件详情里移除。发送的内容由插件决定，可能包含日记摘要。',
  'pluginNetworkAllow': '允许访问',
  'pluginAllowedHosts': '已允许的域名：',
  'pluginNoAllowedHosts': '尚未允许任何域名',
  'pluginConfig': '插件配置',
  'pluginConfigHint': '配置保存在本机插件存储里，API Key 不会上传到我们的服务器。',
  'pluginConfigEndpoint': '接口地址（https）',
  'pluginConfigApiKey': 'API Key',
  'pluginConfigModel': '模型名',
  'pluginConfigSaved': '插件配置已保存',
  'pluginConfigSaving': '保存中…',
  'pluginConfigSaveFailed': '保存失败：{error}',
  'backupShareText': 'Todays 备份',
  'markdownExportTitle': '# Todays 日记导出\n\n',
  'markdownTags': '\n标签：{tags}',
  'notBackupFile': '不是 Todays 的备份文件',
  'moodInUseCannotDelete': '该心情已被使用，无法删除',
  'pluginRunLogDone': '运行完成',
  'pluginRunLogError': '运行异常：{e}',
  'pluginApiFailed': 'API 调用失败：{e}',
  'subscription': 'Todays 订阅',
  'subscriptionSection': '订阅',
  'trialNotActivatedSubtitle': '尚未激活，点击开始 7 天免费试用',
  'paywallSubtitleNotStarted': '试用尚未开始。点击确认后，才从今天起计算 7 天；现在可先只读浏览。',
  'trialActivated': '7 天免费试用已激活',
  'trialNotActivatedBanner': '7 天免费试用尚未激活',
  'goActivate': '去激活',
  'confirmSubscribe': '确认订阅',
  'planTrial': '7 天免费试用',
  'trialFreePrice': '免费',
  'trialCardNote': '无需付款，手动激活当天开始计时',
  'trialEndedBadge': '试用已结束',
  'planYearlyNoteAfdian': '爱发电付款，折合每月 ¥5，到期手动续费',
  'planMonthlyNoteAfdian': '爱发电付款，到期手动续费',
  'planYearlyNotePlay': '谷歌订阅，自动续费',
  'planMonthlyNotePlay': '谷歌订阅，自动续费',
  'subscriptionTermsAfdian':
      '7 天试用免费、无需付款，手动激活当天开始计时。月付/年付通过爱发电购买激活码开通，到期后需手动续费购买新激活码，不会自动扣款。',
  'enterActivationCode': '输入激活码',
  'activationCodeHint': '粘贴或输入激活码',
  'activateCode': '激活',
  'buyOnAfdian': '去爱发电购买',
  'enterCodeSubtitle': '已有兑换码，在此开通',
  'restoreSubtitleAfdian': '换手机后，恢复已激活的权益',
  'restoreSubtitlePlay': '换手机后，恢复已购订阅',
  'transferToThisDevice': '转移到本机',
  'activationSuccess': '激活成功，全部功能已开放，到期日 {date}',
  'codeInvalidFormat': '激活码格式不对，请检查后重试',
  'codeEmpty': '请先输入激活码',
  'codeTooShort': '激活码太短了，请检查是否漏粘贴',
  'codeTooLong': '激活码太长了，请检查是否多粘贴了内容',
  'codeInvalidChars': '激活码只能是字母和数字，请删掉多余符号',
  'activationCodeHelp':
      '卸载重装、换手机或清数据后，输入原来的激活码恢复；已在其他设备使用的，点“恢复 / 转移到本机”。也可以输入爱发电订单号恢复。',
  'restoreOrTransfer': '恢复 / 转移到本机',
  'updateRequired': '当前版本过低，请升级到 {version} 或更高版本',
  'codeNotFound': '激活码不存在，请核对后重试',
  'codeUsedOtherDevice': '这个激活码已在其他设备使用。可以转移到本机，原设备将失效。',
  'codeRevoked': '这个激活码已作废，请重新购买或联系我们',
  'codeRateLimited': '尝试太频繁，请等 10 分钟后再试',
  'codeExpired': '这个激活码已过期，请重新购买续费',
  'orderNotFound': '没找到这个订单，或订单还没关联激活码，请核对订单号',
  'transferLimit': '这个激活码转移次数已达上限，请联系我们处理',
  'transferCooldown': '刚转移过不久，请过段时间再转移',
  'codeWrongApp': '这个激活码不属于 Todays，请核对是否输错应用的码',
  'appUnavailable': '服务暂时不可用，请稍后再试',
  'codeServerError': '服务器配置异常，请联系我们处理',
  'codeNetworkError': '网络连接失败，请检查网络后重试',
  'codeUnknownError': '激活失败，请稍后再试',
  'paywallTitle': '继续记录你的每一天',
  'paywallSubtitleTrial': '试用期间全功能开放，结束前订阅可无缝继续。',
  'trialDaysLeft': '免费试用还剩 {n} 天',
  'trialEndedSubtitle': '免费试用已结束。订阅后恢复全部功能；不订阅也可以只读查看和导出你的日记。',
  'subscribedSubtitle': '你已订阅，全部功能开放。',
  'subscriptionExpiresOn': '当前周期到 {date}',
  'developerModeOn': '开发者模式已开启',
  'developerModeEnabled': '开发者模式已开启，权益视为已订阅',
  'developerModeDisabled': '开发者模式已关闭',
  'planMonthly': '月付',
  'planYearly': '年付',
  'pricePerMonth': '{price} / 月',
  'pricePerYear': '{price} / 年',
  'yearlyBadge': '更划算',
  'subscribeNow': '订阅',
  'startTrial': '开始 7 天免费试用',
  'restorePurchase': '恢复订阅',
  'subscriptionTerms':
      '手动激活后 7 天内全功能开放。订阅通过 Google Play 扣款并自动续费，可随时在 Google Play 订阅管理中取消。价格以商店显示为准。',
  'paywallFeatureWrite': '写日记、配图、加标签，不限篇数',
  'paywallFeatureMood': '心情日历、年度心情图与统计',
  'paywallFeatureExtras': '时光胶囊、自定义通知与插件',
  'paywallFeatureLocal': '数据只保存在你的手机里，不上传',
  'purchaseSuccess': '订阅成功，全部功能已开放',
  'purchaseCancelled': '已取消购买',
  'purchaseFailed': '购买失败，请重试',
  'purchasePending': '购买处理中，完成后会自动开放',
  'restoreDone': '已恢复订阅，全部功能已开放',
  'restoreNone': '没有找到可恢复的订阅',
  'storeUnavailable': '商店暂不可用，请检查网络或稍后再试',
  'readOnlyBanner': '试用已结束，当前为只读模式',
  'trialEndingBanner': '免费试用还剩 {n} 天',
  'viewSubscription': '查看订阅',
  'readOnlyLocked': '只读模式下不能使用此功能，订阅后恢复',
  'subscriptionEndingBanner': '订阅还剩 {n} 天，到期后将变为只读',
  'subscriptionExpiredBanner': '订阅已到期，当前为只读模式，可查看和导出日记',
  'renewNow': '去续费',
  'announcement': '公告',
  'forceUpdateTitle': '需要更新',
  'forceUpdateDefault': '当前版本过低，请更新到最新版本后继续使用。更新前你仍可导出备份。',
  'updateNow': '去更新',
  'exportFirst': '先导出备份',
  'newVersionAvailable': '有新版本 {v}，点此更新',
  'privacyPolicy': '隐私政策',
  'privacyPolicySubtitle': '数据如何保存在你的手机里',
  'privacyPolicyBody':
      '生效日期：2026 年 12 月 13 日\n更新日期：2026 年 12 月 13 日\n\n导言\n欢迎使用 Todays（以下简称「本应用」）。本应用是一款本地优先的日记与心情日历工具。**你的日记、心情记录、标签和图片只保存在你的手机里，不会上传到我们的服务器，也不会同步到云端。**本政策说明本应用处理哪些信息、为什么处理、以及你拥有的权利。请在使用前仔细阅读；点击「同意并继续」即表示你已阅读并同意本政策。\n\n一、我们处理的信息\n下表逐条说明本应用涉及的信息。未列出的信息，我们不收集。\n\n信息类型｜用途｜是否必需\n日记与心情数据（文字、心情、标签、图片）｜在本机记录与展示，仅存本地数据库｜必需（核心功能）\n随机设备标识（应用生成的 UUID）｜激活码校验、权益绑定与换机转移｜使用激活码时必需\n激活码（你输入的）｜校验订阅权益；服务器仅保存其哈希，不保存原文｜使用激活码时必需\n激活码订单号（可选输入）｜恢复已购权益｜可选\n公告/版本配置请求｜显示公告、价格与更新提示，不含日记内容｜自动（可离线使用）\n应用锁 PIN（哈希）与指纹验证结果｜本机解锁验证，不上传｜可选开启\n备份文件｜由你主动导出到你选择的位置｜可选\n插件联网请求（可选开启）｜仅当你为某插件开启联网权限并确认域名后，插件才可通过 https 访问该域名，发送内容由插件决定，可能包含日记摘要；API Key 等配置只存本机｜可选，默认关\n\n**我们不收集通讯录、定位、短信、通话记录，不出售你的数据，应用内没有广告，也没有广告追踪。**\n\n二、权限清单\n通知：用于每日提醒和你自己创建的自定义通知，可在系统设置中关闭。\n精确闹钟：用于让每日提醒准时到达，可在系统设置中关闭，关闭后提醒可能延迟。\n电池优化豁免：减少系统省电对提醒的延迟，可在系统设置中撤销。\n指纹（生物识别）：用于应用锁解锁，验证在本机系统内完成，我们不获取你的指纹数据，可在应用设置中关闭。\n相册/文件选择：用于为日记添加图片、导出备份和日志时选择保存位置，仅在你主动操作时访问你选中的文件。\n插件联网：默认关闭。开启后插件只能通过 https 访问你逐个确认过的域名，本机与内网地址被禁止；你可随时在插件管理里撤销权限或移除已允许域名。\n\n三、第三方服务\n爱发电：国内版激活码的购买渠道，付款在爱发电完成，其处理规则以爱发电的协议与隐私政策为准。\nGoogle Play：海外版订阅的购买与续费渠道，付款与订阅状态由 Google Play 处理。\nCloudflare：激活校验与公告配置接口（api.afdian.kusteo.com）的托管服务，仅传输上表所列的校验信息。\n\n四、数据存储与安全\n日记数据存储在本机应用私有目录；应用锁 PIN 以哈希形式保存。激活校验请求通过 HTTPS 传输，服务器仅保存激活码哈希、设备标识与到期时间。**卸载应用或清除数据会删除本地日记，请提前导出备份。**\n\n五、你的权利\n查阅与导出：你可随时在应用内查看全部日记，并导出 JSON/Markdown 备份。\n删除：你可删除单篇日记，或卸载应用删除全部本地数据；激活权益记录如需删除，请通过联系邮箱提出。\n撤回同意：你可关闭通知、指纹等可选权限；不同意本政策时请停止使用并卸载应用。\n\n六、未成年人\n未成年人应在监护人指导下阅读本政策并使用本应用；付费订阅应取得监护人同意。\n\n七、政策变更\n本政策更新时会在应用内更新生效日期；**涉及数据用途的重大变化会通过公告说明，并可能要求你重新同意。**\n\n八、联系我们\n隐私相关问题请发邮件到 info@kusteo.com。',
  'userAgreement': '用户协议',
  'userAgreementBody':
      '生效日期：2026 年 12 月 13 日\n更新日期：2026 年 12 月 13 日\n\n导言\n欢迎使用 Todays（以下简称「本应用」）。本协议是你与本应用提供方之间关于下载、安装与使用本应用的约定。**请仔细阅读，特别是付费订阅、责任限制等加粗条款。**点击「同意并继续」即表示你接受本协议与《隐私政策》；不同意请停止使用并卸载。\n\n一、定义\n「服务」指本应用提供的日记记录、心情日历、统计、提醒、备份导出、插件等功能。「激活码」指通过爱发电购买后用于开通订阅权益的兑换码。「订阅」指按月或按年付费获得全部功能的权益。\n\n二、服务内容\n本应用为本地优先工具：**日记与心情数据只保存在你的手机里，不提供云同步。**公告、价格与版本配置会联网拉取；离线时核心记录功能可正常使用。服务内容可能随版本更新增减，重大变化会通过公告说明。\n\n三、账号与设备\n本应用不设账号系统。激活码权益与随机生成的设备标识绑定；换机或重装后可用原激活码恢复或转移，转移后原设备权益失效。**请妥善保管激活码，遗失可能无法恢复权益。**\n\n四、付费订阅与退款\n7 天免费试用需手动激活，激活当天起算，试用结束未订阅将进入只读模式（可查看与导出，不可写入）。\n国内版通过爱发电购买激活码开通，**到期后需手动续费，不会自动扣款**；海外版通过 Google Play 订阅并自动续费，可随时在 Google Play 取消。\n**退款以购买渠道（爱发电或 Google Play）的规则为准**；已激活并使用的激活码一般不支持退款，法律法规另有规定的除外。\n\n五、用户行为规范\n你不得：破解、倒卖、批量生成或滥用激活码；绕过付费或试用限制；对本应用进行反向工程后用于商业分发（法律法规允许的除外）；利用本应用从事违法活动。违反者我们有权作废相关激活码并停止提供服务。\n\n六、知识产权\n本应用的软件、界面与标识归提供方所有；你记录的日记内容归你所有，我们不主张任何权利。\n\n七、隐私与数据\n数据处理方式见《隐私政策》。简言之：日记只存本地；激活校验仅发送设备标识与激活码（服务器存哈希）；不收集通讯录与定位；无广告追踪。\n\n八、权限说明\n通知、精确闹钟、电池优化豁免、指纹、相册/文件等权限的用途与关闭方式见《隐私政策》权限清单，均为对应功能所必需或可选。\n\n九、第三方服务\n爱发电、Google Play、Cloudflare 等第三方服务的规则以其各自协议为准，因第三方服务中断导致的问题，我们会协助排查但不承担其责任。\n\n十、数据存储与安全\n**本地数据的安全由你的设备环境决定。卸载、清除数据、设备损坏或遗失可能导致日记丢失，请定期导出备份。**\n\n十一、用户权利\n你可随时查看、导出、删除你的日记；可关闭可选权限；可停止使用并卸载应用。\n\n十二、未成年人\n未成年人应在监护人指导下使用；付费订阅应取得监护人同意。\n\n十三、免责与责任限制\n本应用按「现状」提供。我们努力保证稳定可用，但不保证服务不中断或无错误。**在法律允许范围内，因本地数据丢失、第三方服务中断、不可抗力造成的损失，我们不承担赔偿责任；我们的总责任不超过你就本服务实际支付的金额。**\n\n十四、协议变更\n本协议更新时会在应用内更新日期；**重大变更会通过公告说明，并可能要求重新同意。**继续使用即视为接受更新后的协议。\n\n十五、争议解决\n本协议适用中华人民共和国法律。争议应先友好协商；协商不成的，提交提供方所在地有管辖权的人民法院解决。法律法规对管辖另有规定的，从其规定。\n\n十六、联系方式\n问题与建议请发邮件到 info@kusteo.com。',
  'agreeContinue': '同意并继续',
  'disagree': '不同意',
  'agreementTitle': '用户协议与隐私政策',
  'agreementIntro': '欢迎使用 Todays。你的日记只保存在这台手机里，不上云。使用前请阅读并同意《用户协议》与《隐私政策》。',
  'disagreeHint': '不同意将无法使用 Todays。你可以退出应用，或重新阅读协议。',
  'exitApp': '退出应用',
};

const Map<String, String> _enMap = {
  'cancel': 'Cancel',
  'confirm': 'OK',
  'delete': 'Delete',
  'edit': 'Edit',
  'close': 'Close',
  'save': 'Save',
  'search': 'Search',
  'settings': 'Settings',
  'goSettings': 'Settings',
  'goEnable': 'Turn on',
  'enabled': 'On',
  'untitled': '(Untitled)',
  'loadFailed': 'Could not load: {e}',
  'moodLoadFailed': 'Could not load moods: {e}',
  'tagLoadFailed': 'Could not load tags: {e}',
  'saveFailed': 'Could not save: {e}',
  'mood_happy': 'Happy',
  'mood_calm': 'Calm',
  'mood_neutral': 'Okay',
  'mood_sad': 'Sad',
  'mood_anxious': 'Anxious',
  'mood_angry': 'Angry',
  'mood_excited': 'Excited',
  'mood_tired': 'Tired',
  'backToToday': 'Back to today',
  'writeDiary': 'Write',
  'diaryCount': '{n} entries',
  'noDiaryToday': 'Nothing here yet today. Write down what is on your mind.',
  'pickYearMonth': 'Jump to month',
  'year': 'Year',
  'month': 'Month',
  'manualInput': 'Type it in',
  'yearHint': 'e.g. 2026',
  'manualInputHint': 'Or type a year and month, then tap OK to jump there',
  'yearMonthRangeError': 'Year 1900–2100, month 1–12',
  'writeSomethingFirst': 'Write something first',
  'discardEditTitle': 'Discard changes?',
  'discardEditBody':
      'Unsaved changes will be lost (your draft is auto-saved for next time).',
  'keepWriting': 'Keep writing',
  'discard': 'Discard',
  'editDiary': 'Edit entry',
  'todayMood': "Today's mood",
  'titleHint': 'Give today a title',
  'bodyHint': 'Write what is on your mind…',
  'tags': 'Tags',
  'customTag': '+ New',
  'images': 'Photos',
  'pickFromAlbum': 'Choose from album',
  'newTag': 'New tag',
  'tagName': 'Tag name',
  'deleteDiaryTitle': 'Delete this entry?',
  'deleteDiaryBody':
      'Only this entry is deleted. Other entries and the mood for this day stay.',
  'diaryNotFound': 'This entry does not exist or was deleted',
  'createdUpdated': 'Created {created}　Updated {updated}',
  'searchHint': 'Search titles or text…',
  'startDate': 'Start date',
  'endDate': 'End date',
  'searchPrompt': 'Enter a keyword or pick filters, then tap Search',
  'searchNoResult': 'No entries found',
  'moodStats': 'Mood stats',
  'statsLoadFailed': 'Could not load stats: {e}',
  'yearMoodDistribution': '{year} mood breakdown',
  'daysCount': '{n} days',
  'annualMoodMap': 'Year in moods',
  'annualMoodMapHint': 'Tap any day to see that day on the home screen',
  'streak': 'Day streak',
  'totalEntries': 'Total entries',
  'entriesCount': '{n}',
  'topMood': 'Most common mood',
  'capsule': 'Time capsule',
  'writeLetter': 'Write to your future self',
  'writeLetterFab': 'Write a letter',
  'letterTitleOptional': 'Title (optional)',
  'letterBodyHint': 'Dear future me…',
  'openDate': 'Open on',
  'seal': 'Seal it',
  'capsuleNotYet': 'Not time yet ({date}). Hang tight.',
  'letterToFuture': 'A letter to the future',
  'putAway': 'Put away',
  'capsuleEmpty': 'No time capsules yet.\nWrite a letter to your future self.',
  'capsuleOpenDate': 'Opens: {date}',
  'capsuleReady': 'Ready to open',
  'read': 'Read',
  'deleteLetterTitle': 'Delete this letter?',
  'skip': 'Skip',
  'next': 'Next',
  'startUsing': 'Get started',
  'ob1Title': 'A little every day',
  'ob1Body':
      'Write right on the calendar. Multiple entries a day, with photos and tags — every day stays with its date.',
  'ob2Title': 'One mood a day',
  'ob2Body':
      'Happy, calm, sad, anxious… pick one mood a day and the calendar remembers it in color, so a glance tells you how the month felt.',
  'ob3Title': 'Look back on your year',
  'ob3Body':
      'The year-in-moods map lays out all 365 days, stats show your most common mood, and search finds any entry in a tap.',
  'ob4Title': 'Your data stays yours',
  'ob4Body':
      'Entries live only on your phone by default — nothing is uploaded. Set an app lock, export backups, or seal a time capsule for future you.',
  'wrongPin': 'Wrong PIN, try again',
  'fingerprintNotEnrolled':
      'No fingerprint is enrolled on this device. Unlock with your PIN.',
  'fingerprintUnsupported':
      'Fingerprint unlock is not supported on this device. Unlock with your PIN.',
  'fingerprintUnavailable':
      'Fingerprint unlock is unavailable right now. Unlock with your PIN.',
  'lockedTitle': 'Todays is locked',
  'unlockSubtitleFingerprint': 'Enter your PIN, or use your fingerprint',
  'unlockSubtitlePin': 'Enter your app PIN',
  'useFingerprint': 'Use fingerprint',
  'deleteDigit': 'Delete',
  'fpReason': 'Use your fingerprint to unlock Todays',
  'fpTitle': 'Fingerprint unlock',
  'fpHint': 'Verify your fingerprint',
  'fpNotRecognized': 'Fingerprint not recognized, try again',
  'fpSuccess': 'Verified',
  'fpRequiredTitle': 'Enroll a fingerprint first',
  'fpDeviceCredTitle': 'Set a screen lock first',
  'fpDeviceCredDesc': 'Set a screen lock PIN in system settings first',
  'fpGoSettingsDesc':
      'No fingerprint is enrolled on this device. Add one in system settings.',
  'usePassword': 'Use PIN',
  'biometricSetupDesc':
      'Biometrics are not set up on this device. Turn them on in system settings.',
  'biometricLockedOut':
      'Biometrics are locked. Lock and unlock your screen, then try again.',
  'fingerprintLockedOut':
      'Too many attempts. Fingerprint is temporarily locked — unlock with your PIN.',
  'fingerprintFailed': 'Fingerprint unlock failed. Unlock with your PIN.',
  'fingerprintNotPassed':
      'Fingerprint not verified. Try again or enter your PIN.',
  'pluginUninstalledMsg':
      'Plugin code, permissions and its stored data were deleted. Your diary and moods are not affected.',
  'appearance': 'Appearance',
  'theme': 'Theme',
  'themeSubtitle': 'Choose light, dark or follow system',
  'language': 'Language',
  'languageSubtitle': 'Choose the interface language',
  'followSystem': 'Follow system',
  'light': 'Light',
  'dark': 'Dark',
  'weekStartDay': 'Week starts on',
  'weekStartSubtitle': 'Set the first day of each calendar week',
  'monday': 'Monday',
  'sunday': 'Sunday',
  'records': 'Your records',
  'searchDiary': 'Search entries',
  'searchDiarySubtitle': 'Find entries by keyword and date',
  'moodStatsEntry': 'Mood stats & year in moods',
  'moodStatsSubtitle': 'See mood patterns and yearly changes',
  'capsuleSubtitle': 'Write a letter to your future self',
  'reminderAndPrivacy': 'Privacy',
  'data': 'Data',
  'exportBackup': 'Export backup (JSON)',
  'exportBackupSubtitle': 'Entries, moods and tags — share or save it',
  'restoreBackup': 'Restore from backup',
  'restoreBackupSubtitle': 'Pick a JSON backup; duplicates are skipped',
  'restoredCount': 'Restored {n} entries',
  'restoreFailed': 'Restore failed: {e}',
  'extensions': 'Extensions',
  'pluginManager': 'Plugins',
  'pluginManagerSubtitle': 'Import, enable and remove JavaScript plugins',
  'about': 'About',
  'aboutVersion': 'Version {v} · Data stays on this device',
  'contactUs': 'Contact us',
  'contactUsSubtitle': 'Email us with feedback or questions',
  'contactEmailSubject': 'Todays feedback',
  'openMailFailed': 'No mail app available',
  'viewMore': 'Learn more',
  'viewMoreSubtitle': 'Open the official website to learn more',
  'openLinkFailed': 'Could not open the link. Check your connection.',
  'reminderTime': 'Reminder time',
  'reminderTimeSubtitle': 'Choose when the daily reminder arrives',
  'dailyReminderOffSubtitle': 'Off — turn on for a daily writing nudge',
  'dailyReminder': 'Daily reminder',
  'dailyReminderSubtitle': 'Remind me to write at {time} every day',
  'turnedOff': 'Off',
  'exactAlarm': 'Exact alarms',
  'exactAlarmOn': 'On — reminders arrive on time',
  'exactAlarmOff': 'Off — reminders may be delayed',
  'exactAlarmOpenFailed':
      'Could not open exact alarm settings. Turn it on in system settings.',
  'batteryOptimization': 'Battery optimization',
  'batteryExempt': 'Exempt — background reminders are reliable',
  'batteryNotExempt': 'Not exempt — reminders may be delayed',
  'batteryOpenFailed':
      'Could not open battery settings. Turn it on in system settings.',
  'exactAlarmRescheduled':
      'Exact alarms are on. Your daily reminder is set to arrive on time.',
  'notificationPermissionOff':
      'Notifications are off, so reminders cannot appear. Turn them on in Settings.',
  'reminderScheduleFailed':
      'Could not schedule the reminder. Try again (restart the app if it keeps failing).',
  'customNotification': 'Custom notification',
  'customNotificationSubtitle': 'Write something and send it now or later',
  'customNotificationSheetSubtitle': 'Turn your words into a notification',
  'notifTitleOptional': 'Title (optional)',
  'notifTitleHint': 'Defaults to Todays',
  'notifBody': 'Message',
  'notifBodyHint': 'What do you want to remind yourself?',
  'sendNow': 'Send now',
  'sendScheduled': 'Schedule',
  'notificationTime': 'Notification time',
  'sending': 'Sending…',
  'sendNotification': 'Send notification',
  'writeNotifContentFirst': 'Write a message first',
  'customNotifScheduledNow':
      'Custom notification set — watch for it in 3 seconds',
  'customNotifScheduledAt': 'Custom notification set for {when}',
  'today': 'today',
  'tomorrow': 'tomorrow',
  'notifPermissionOffShort':
      'Notifications are off. Turn them on in system settings.',
  'notifSendFailed': 'Could not send the notification. Try again.',
  'setAppPin': 'Set app PIN',
  'pinLengthHint': '4–6 digits',
  'appLockSetupFailed': 'Could not set up the app lock. Try again.',
  'appLockEnabled': 'App lock is on',
  'disableAppLockTitle': 'Turn off app lock?',
  'disableAppLockBody':
      'Opening the app will no longer require a PIN or fingerprint.',
  'disable': 'Turn off',
  'disableFailed': 'Could not turn it off. Try again.',
  'appLock': 'App lock',
  'appLockSubtitle': 'Require a PIN or fingerprint to open the app',
  'logExportTapMore': 'Tap {n} more times to export logs',
  'openingLogExport': 'Opening log export…',
  'logSaved': 'Logs saved',
  'logExportCancelled': 'Log export cancelled',
  'logExportFailed': 'Could not save logs. Try again.',
  'reminderChannelName': 'Daily writing reminder',
  'reminderChannelDesc': 'A daily nudge to write in your diary',
  'reminderDefaultBody': 'How was today? Write down what is on your mind.',
  'pluginInstalled': 'Installed plugin: {name}',
  'importFailed': 'Import failed: {e}',
  'installPlugin': 'Install plugin: {name}',
  'pluginVersion': 'Version {v}',
  'pluginPermissionsIntro':
      'This plugin asks for these permissions (uncheck any you like):',
  'pluginNoPermissions': 'This plugin asks for no permissions.',
  'install': 'Install',
  'pluginRunFailed': 'Plugin failed — see the run log',
  'pluginRunDone': 'Plugin finished',
  'pluginRun': 'Run plugin',
  'pluginRunning': 'Running "{name}"…',
  'pluginNoneEnabled': 'No enabled plugins — turn one on first',
  'pluginDisabledHint': '"{name}" is disabled — turn it on first',
  'pluginVersionLine': 'Version: {v}',
  'pluginAuthorLine': 'Author: {a}',
  'pluginPermissionsRevoke': 'Permissions (revoke anytime):',
  'pluginRunLog': 'Run log:',
  'pluginNotRunYet': 'Not run yet',
  'pluginLastResult': 'Last result:',
  'pluginEmpty':
      'No plugins installed yet.\nTap + to import a .js plugin file.\n\nThe sample MoodStatistics.js is in assets/plugins/.',
  'uninstallPlugin': 'Uninstall {name}?',
  'uninstallPluginBody':
      'The plugin code, its permissions and its own stored data will be deleted. Your diary and moods are not affected.',
  'uninstall': 'Uninstall',
  'runEnabledPlugins': 'Run enabled plugins',
  'importPlugin': 'Import plugin',
  'perm_diaryRead_name': 'Read entries',
  'perm_diaryRead_desc': 'Let the plugin read your diary entries',
  'perm_diaryCreate_name': 'Create entries',
  'perm_diaryCreate_desc': 'Let the plugin create entries for you',
  'perm_diaryUpdate_name': 'Edit entries',
  'perm_diaryUpdate_desc': 'Let the plugin edit your entries',
  'perm_diaryDelete_name': 'Delete entries',
  'perm_diaryDelete_desc':
      'Let the plugin ask to delete entries — you confirm every time',
  'perm_moodRead_name': 'Read moods',
  'perm_moodRead_desc': 'Let the plugin read your mood records',
  'perm_moodWrite_name': 'Change moods',
  'perm_moodWrite_desc': 'Let the plugin change your daily mood',
  'perm_uiWidgets_name': 'Interface extensions',
  'perm_uiWidgets_desc':
      'Let the plugin add widgets and tools to the home screen',
  'perm_notifications_name': 'Local reminders',
  'perm_notifications_desc': 'Let the plugin create local reminders',
  'perm_storage_name': 'Plugin storage',
  'perm_storage_desc':
      'Let the plugin save its own data, isolated from other plugins',
  'perm_network_name': 'Network',
  'perm_network_desc':
      'Let the plugin reach https domains you approve (off by default)',
  'pluginNetworkConfirmTitle': 'Allow plugin network access?',
  'pluginNetworkConfirmBody':
      'Plugin "{name}" wants to reach {host}. Once allowed, it will not ask again for this domain; you can remove it in plugin details. The plugin decides what to send, which may include diary summaries.',
  'pluginNetworkAllow': 'Allow',
  'pluginAllowedHosts': 'Allowed domains:',
  'pluginNoAllowedHosts': 'No domains allowed yet',
  'pluginConfig': 'Plugin config',
  'pluginConfigHint':
      'Stored locally in plugin storage. Your API key is never sent to our servers.',
  'pluginConfigEndpoint': 'Endpoint (https)',
  'pluginConfigApiKey': 'API key',
  'pluginConfigModel': 'Model',
  'pluginConfigSaved': 'Plugin config saved',
  'pluginConfigSaving': 'Saving…',
  'pluginConfigSaveFailed': 'Save failed: {error}',
  'backupShareText': 'Todays backup',
  'markdownExportTitle': '# Todays diary export\n\n',
  'markdownTags': '\nTags: {tags}',
  'notBackupFile': 'Not a Todays backup file',
  'moodInUseCannotDelete': 'This mood is in use and cannot be deleted',
  'pluginRunLogDone': 'Finished',
  'pluginRunLogError': 'Run error: {e}',
  'pluginApiFailed': 'API call failed: {e}',
  'subscription': 'Todays subscription',
  'subscriptionSection': 'Subscription',
  'trialNotActivatedSubtitle': 'Not activated — start your 7-day free trial',
  'paywallSubtitleNotStarted':
      'Your trial has not started. It begins today only when you confirm; browse read-only for now.',
  'trialActivated': 'Your 7-day free trial is active',
  'trialNotActivatedBanner': 'Your 7-day free trial is not activated',
  'goActivate': 'Activate',
  'confirmSubscribe': 'Confirm subscription',
  'planTrial': '7-day free trial',
  'trialFreePrice': 'Free',
  'trialCardNote': 'No payment needed. Starts the day you activate it.',
  'trialEndedBadge': 'Trial ended',
  'planYearlyNoteAfdian': 'Pay on Afdian (¥5/mo), renew manually',
  'planMonthlyNoteAfdian': 'Pay on Afdian, renew manually',
  'planYearlyNotePlay': 'Google subscription, auto-renews',
  'planMonthlyNotePlay': 'Google subscription, auto-renews',
  'subscriptionTermsAfdian':
      'The 7-day trial is free with no payment, and starts the day you activate it. Monthly and yearly plans are activated with a code bought on Afdian; when it expires you renew manually with a new code — nothing is charged automatically.',
  'enterActivationCode': 'Enter activation code',
  'activationCodeHint': 'Paste or type your activation code',
  'activateCode': 'Activate',
  'buyOnAfdian': 'Buy on Afdian',
  'enterCodeSubtitle': 'Have a code? Activate it here',
  'restoreSubtitleAfdian': 'New phone? Restore your activated access',
  'restoreSubtitlePlay': 'New phone? Restore your subscription',
  'transferToThisDevice': 'Transfer to this device',
  'activationSuccess': 'Activated — everything is unlocked until {date}',
  'codeInvalidFormat': 'That code format looks wrong. Check it and try again.',
  'codeEmpty': 'Enter your activation code first.',
  'codeTooShort': 'That code is too short — part of it may be missing.',
  'codeTooLong': 'That code is too long — extra text may be included.',
  'codeInvalidChars':
      'Codes use letters and numbers only. Remove extra symbols.',
  'activationCodeHelp':
      'After reinstalling, switching phones or clearing data, enter your original code to restore. If it is in use on another device, tap "Restore / transfer here". An Afdian order number works too.',
  'restoreOrTransfer': 'Restore / transfer here',
  'updateRequired': 'Please update to version {version} or later.',
  'codeNotFound': 'Activation code not found. Check it and try again.',
  'codeUsedOtherDevice':
      'This code is already in use on another device. You can transfer it here; the other device will lose access.',
  'codeRevoked': 'This code has been revoked. Buy a new one or contact us.',
  'codeRateLimited': 'Too many attempts. Wait 10 minutes and try again.',
  'codeExpired': 'This code has expired. Buy a new one to renew.',
  'orderNotFound':
      'Order not found, or not linked to a code yet. Check the order number.',
  'transferLimit':
      'This code has reached its transfer limit. Contact us for help.',
  'transferCooldown': 'This code was transferred recently. Try again later.',
  'codeWrongApp':
      'This code is not for Todays. Check you entered the right code.',
  'appUnavailable': 'Service temporarily unavailable. Try again later.',
  'codeServerError': 'Server configuration error. Contact us for help.',
  'codeNetworkError': 'Network error. Check your connection and try again.',
  'codeUnknownError': 'Activation failed. Please try again later.',
  'paywallTitle': 'Keep recording every day',
  'paywallSubtitleTrial':
      'Everything is unlocked during your trial. Subscribe before it ends to continue seamlessly.',
  'trialDaysLeft': '{n} days left in your free trial',
  'trialEndedSubtitle':
      'Your free trial has ended. Subscribe to unlock everything again — or keep reading and exporting your entries in read-only mode.',
  'subscribedSubtitle': 'You are subscribed. Everything is unlocked.',
  'subscriptionExpiresOn': 'Current period ends {date}',
  'developerModeOn': 'Developer mode is on',
  'developerModeEnabled': 'Developer mode on — treated as subscribed',
  'developerModeDisabled': 'Developer mode off',
  'planMonthly': 'Monthly',
  'planYearly': 'Yearly',
  'pricePerMonth': '{price} / month',
  'pricePerYear': '{price} / year',
  'yearlyBadge': 'Best value',
  'subscribeNow': 'Subscribe',
  'startTrial': 'Start 7-day free trial',
  'restorePurchase': 'Restore subscription',
  'subscriptionTerms':
      'Everything unlocks for 7 days after manual activation. Subscriptions are billed through Google Play and renew automatically; cancel anytime in Google Play. Prices are as shown in the store.',
  'paywallFeatureWrite': 'Unlimited entries, photos and tags',
  'paywallFeatureMood': 'Mood calendar, year in moods and stats',
  'paywallFeatureExtras': 'Time capsules, custom notifications and plugins',
  'paywallFeatureLocal': 'Your data stays on your phone — never uploaded',
  'purchaseSuccess': 'Subscribed — everything is unlocked',
  'purchaseCancelled': 'Purchase cancelled',
  'purchaseFailed': 'Purchase failed. Try again.',
  'purchasePending': 'Purchase is processing and will unlock when done',
  'restoreDone': 'Subscription restored — everything is unlocked',
  'restoreNone': 'No subscription found to restore',
  'storeUnavailable':
      'The store is unavailable right now. Check your connection and try again.',
  'readOnlyBanner': 'Trial ended — read-only mode',
  'trialEndingBanner': '{n} days left in your free trial',
  'viewSubscription': 'View subscription',
  'readOnlyLocked': 'Not available in read-only mode. Subscribe to unlock.',
  'subscriptionEndingBanner': 'Subscription ends in {n} days — then read-only',
  'subscriptionExpiredBanner':
      'Subscription expired — read-only mode. You can still read and export.',
  'renewNow': 'Renew',
  'announcement': 'Announcement',
  'forceUpdateTitle': 'Update required',
  'forceUpdateDefault':
      'This version is too old. Please update to continue. You can still export a backup first.',
  'updateNow': 'Update now',
  'exportFirst': 'Export backup first',
  'newVersionAvailable': 'Version {v} is available — tap to update',
  'privacyPolicy': 'Privacy Policy',
  'privacyPolicySubtitle': 'How your data stays on your phone',
  'privacyPolicyBody':
      "Effective date: December 13, 2026\nLast updated: December 13, 2026\n\nIntroduction\nWelcome to Todays (the \"App\"), a local-first journal and mood calendar. **Your entries, moods, tags and photos stay on your phone. They are never uploaded to our servers or synced to the cloud.** This policy explains what information the App handles, why, and your rights. By tapping \"Agree and continue\" you confirm you have read and accepted this policy.\n\n1. Information we handle\nThe table below lists every type of information involved. Anything not listed is not collected.\n\nInformation | Purpose | Required?\nJournal and mood data (text, moods, tags, photos) | Recorded and shown on this device only | Yes (core feature)\nRandom device ID (generated by the App) | Activation checks, entitlement binding, device transfer | When using a code\nActivation code (entered by you) | Verifying subscription access; the server stores only a hash | When using a code\nAfdian order number (optional) | Restoring purchased access | Optional\nAnnouncement/version config requests | Notices, pricing and update prompts; no journal content | Automatic (works offline)\nApp-lock PIN (hashed) and fingerprint result | On-device unlock; never uploaded | Optional\nBackup files | Exported by you to a place you choose | Optional\nPlugin network requests (optional) | Only after you enable network permission for a plugin and approve a domain can it reach that domain over https; the plugin decides what to send, which may include journal summaries; API keys stay on this device | Optional, off by default\n\n**We do not collect contacts, location, messages or call history. We do not sell your data. There are no ads and no ad tracking.**\n\n2. Permissions\nNotifications: daily reminders and custom notifications you create; can be turned off in system settings.\nExact alarms: so reminders arrive on time; can be turned off, reminders may then be delayed.\nBattery optimization exemption: reduces system power-saving delays; can be revoked in system settings.\nFingerprint (biometrics): app-lock unlock, verified by the system on-device; we never receive fingerprint data; can be turned off in the App.\nPhotos/files: adding photos to entries and choosing where backups/logs are saved, only for files you pick.\nPlugin network: off by default. When enabled, a plugin can only reach https domains you approve one by one; local and private addresses are blocked. Revoke the permission or remove approved domains anytime in plugin management.\n\n3. Third-party services\nAfdian: purchase channel for activation codes in the domestic edition; payment is completed on Afdian under its terms.\nGoogle Play: purchase and renewal channel for subscriptions in the overseas edition.\nCloudflare: hosting for the activation and config API (api.afdian.kusteo.com), carrying only the check data listed above.\n\n4. Storage and security\nJournal data is stored in the App's private on-device storage; the app-lock PIN is stored hashed. Activation checks travel over HTTPS; the server keeps only the code hash, device ID and expiry date. **Uninstalling the App or clearing its data deletes local entries — export a backup first.**\n\n5. Your rights\nAccess and export: view all entries anytime and export JSON/Markdown backups.\nDeletion: delete individual entries, or uninstall to remove all local data; email us to delete activation records.\nWithdraw consent: turn off optional permissions anytime; if you do not agree with this policy, stop using and uninstall the App.\n\n6. Minors\nMinors should read this policy and use the App with a guardian's guidance; paid subscriptions require guardian consent.\n\n7. Changes\nUpdates will change the effective date in the App. **Material changes to how data is used will be announced and may require your consent again.**\n\n8. Contact\nFor privacy questions, email info@kusteo.com.",
  'userAgreement': 'Terms of Service',
  'userAgreementBody':
      "Effective date: December 13, 2026\nLast updated: December 13, 2026\n\nIntroduction\nWelcome to Todays (the \"App\"). These terms govern your download, installation and use of the App. **Please read carefully, especially the bold clauses on paid subscriptions and liability.** Tapping \"Agree and continue\" means you accept these terms and the Privacy Policy; otherwise stop using and uninstall the App.\n\n1. Definitions\n\"Service\" means the journaling, mood calendar, statistics, reminders, backup export, plugins and related features. \"Activation code\" means a code bought on Afdian to unlock subscription access. \"Subscription\" means paid monthly or yearly access to all features.\n\n2. The Service\nThe App is local-first: **your journal and mood data stay on your phone; there is no cloud sync.** Announcements, pricing and version config are fetched online; core journaling works offline. Features may change between versions; material changes will be announced.\n\n3. Accounts and devices\nThere is no account system. Code-based access is bound to a randomly generated device ID; after switching phones or reinstalling you can restore or transfer with your original code, which deactivates the old device. **Keep your code safe — a lost code may mean lost access.**\n\n4. Paid subscriptions and refunds\nThe 7-day free trial must be activated manually and starts that day. After it ends without a subscription, the App becomes read-only (reading and exporting still work).\nThe domestic edition is activated with Afdian codes and **renews manually — nothing is charged automatically**. The overseas edition subscribes through Google Play with auto-renewal, cancellable anytime in Google Play.\n**Refunds follow the rules of the purchase channel (Afdian or Google Play).** Activated and used codes are generally non-refundable, except where law requires otherwise.\n\n5. Acceptable use\nYou must not crack, resell, mass-generate or abuse activation codes; bypass payment or trial limits; reverse-engineer the App for commercial redistribution (except where law permits); or use the App for unlawful activity. Violations may lead to codes being revoked and service being withdrawn.\n\n6. Intellectual property\nThe App's software, interface and marks belong to the provider. Your journal content belongs to you; we claim no rights over it.\n\n7. Privacy and data\nSee the Privacy Policy. In short: journals stay on-device; activation checks send only a device ID and code (stored hashed); no contacts or location; no ad tracking.\n\n8. Permissions\nPurposes and opt-outs for notifications, exact alarms, battery exemption, fingerprint and photos/files are listed in the Privacy Policy.\n\n9. Third-party services\nAfdian, Google Play and Cloudflare operate under their own terms. We will help troubleshoot third-party outages but are not responsible for them.\n\n10. Storage and security\n**Local data safety depends on your device. Uninstalling, clearing data, device damage or loss can destroy entries — export backups regularly.**\n\n11. Your rights\nView, export and delete your entries anytime; turn off optional permissions; stop using and uninstall the App.\n\n12. Minors\nMinors should use the App with guardian guidance; paid subscriptions require guardian consent.\n\n13. Disclaimer and liability\nThe App is provided \"as is\". We work to keep it stable but do not guarantee uninterrupted or error-free service. **To the extent permitted by law, we are not liable for local data loss, third-party outages or force majeure; our total liability will not exceed what you actually paid for the Service.**\n\n14. Changes\nUpdates will change the date in the App. **Material changes will be announced and may require consent again.** Continued use means acceptance.\n\n15. Disputes\nThese terms are governed by the laws of the People's Republic of China. Disputes should first be negotiated; failing that, they will be submitted to a competent court where the provider is located, unless law provides otherwise.\n\n16. Contact\nEmail info@kusteo.com with questions or feedback.",
  'agreeContinue': 'Agree and continue',
  'disagree': 'Disagree',
  'agreementTitle': 'Terms & Privacy Policy',
  'agreementIntro':
      'Welcome to Todays. Your journal stays on this phone — never uploaded. Please read and agree to the Terms of Service and Privacy Policy before continuing.',
  'disagreeHint':
      'Without agreeing you cannot use Todays. You can exit the app or read the terms again.',
  'exitApp': 'Exit app',
};
