import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:todays/infrastructure/logging/app_logger.dart';
import 'package:todays/infrastructure/system/app_settings_opener.dart';
import 'package:todays/l10n/app_strings.dart';

/// 每日提醒排程失败的原因（设置页据此给不同的提示，
/// 不要把所有失败都叫“授权失败”）。
enum ReminderScheduleFailure {
  /// 通知权限被拒：Android 13+ 的 POST_NOTIFICATIONS 没给，
  /// 或用户在系统设置里关了 Todays 的通知。
  notificationPermissionDenied,

  /// 排程本身失败：插件初始化异常、闹钟排程抛异常等，
  /// 与通知权限无关。
  schedulingFailed,
}

/// 实际使用的闹钟模式。
enum ReminderAlarmMode {
  /// 已获精确闹钟权限：exactAllowWhileIdle，准时触发。
  exact,

  /// 未获精确闹钟权限或状态未知：inexactAllowWhileIdle，
  /// 系统可能合并或延迟触发。
  inexact,
}

extension ReminderAlarmModeDetails on ReminderAlarmMode {
  AndroidScheduleMode get androidScheduleMode => switch (this) {
        ReminderAlarmMode.exact => AndroidScheduleMode.exactAllowWhileIdle,
        ReminderAlarmMode.inexact => AndroidScheduleMode.inexactAllowWhileIdle,
      };

  String get logName => switch (this) {
        ReminderAlarmMode.exact => 'exactAllowWhileIdle',
        ReminderAlarmMode.inexact => 'inexactAllowWhileIdle',
      };
}

/// 每日提醒排程结果：ok 为 true 即排程成功；
/// 失败时 failure 说明是哪一种失败，成功时 mode 说明实际模式。
class ReminderScheduleResult {
  const ReminderScheduleResult._(this.ok, this.failure, this.mode);

  const ReminderScheduleResult.success({ReminderAlarmMode? mode})
      : this._(true, null, mode);

  const ReminderScheduleResult.failure(ReminderScheduleFailure failure)
      : this._(false, failure, null);

  final bool ok;
  final ReminderScheduleFailure? failure;
  final ReminderAlarmMode? mode;
}

/// 每日提醒服务（本地通知，不依赖网络）。
///
/// 之前版本的问题（2026-12-08 实测定位）：
/// - `main.dart` 从没调过 `tz.initializeTimeZones()`，`tz.local` 是
///   `late` 变量，`scheduleDaily` 一调就抛 LateInitializationError，
///   提醒永远排不上去，开关看着开了、实际从不响；
/// - 用 `AndroidScheduleMode.exactAllowWhileIdle`，Android 12+ 需要
///   SCHEDULE_EXACT_ALARM 权限，Manifest 里没声明，同样会抛；
/// - Android 13+ 需要 POST_NOTIFICATIONS 权限，从没声明也没请求。
///
/// 2026-12-10 用户反馈“给了权限也不好使”，再次定位到真正的
/// 主因（上面三条都修了还是不响）：
/// - **Manifest 里没声明插件要求的两个 receiver。**
///   flutter_local_notifications v16 起只在自己的 Manifest 里声明
///   POST_NOTIFICATIONS + VIBRATE，README 明确要求应用自己在
///   AndroidManifest.xml 里声明
///   `ScheduledNotificationReceiver`（闹钟到点后靠它把通知弹出来）
///   和 `ScheduledNotificationBootReceiver`（重启后靠它从缓存里
///   重排提醒），外加 RECEIVE_BOOT_COMPLETED 权限。本项目之前
///   一个 receiver 都没声明：排程调用本身成功（scheduleDaily
///   返回 true、开关保持开启），但闹钟到点后 PendingIntent 广播
///   无人接收，直接被系统丢掉，通知永远弹不出来；重启后也一样
///   没人重排。修法见 android/app/src/main/AndroidManifest.xml。
/// - **启动时从不重排提醒。**排程只在设置页开关时调一次；
///   应用被系统杀掉或强制停止后 AlarmManager 的闹钟会被清除，
///   下次打开 App 若不重排，提醒就没了。修法：启动时
///   （app.dart _RootGate）读设置，已开启就重新 scheduleDaily
///   （同 id 1001，幂等）；`ensureScheduled` 只在已开启时才调，
///   且启动时不弹权限框（见 scheduleDaily 的 requestPermission
///   参数）。
/// - **通知渠道重要性没设。**AndroidNotificationDetails 默认
///   Importance.defaultImportance：通知只静默躺在通知栏里，
///   不响铃、不横幅、不震动，用户感知就是“不响”。修法：
///   importance/priority 均设为 high。注意渠道一旦建好重要性就
///   改不了——但本项目之前从没有一条通知真正弹出来过，渠道
///   'todays_daily' 在用户手机上还没建过，所以沿用原 id 安全。
///
/// 2026-12-10 补充（用户：普通安卓手机、非小米；现象是开提醒时
/// “都没有反应，显示授权失败”）：
/// - 代码里根本没有“授权失败”四个字：用户看到的只能是设置页的
///   “提醒设置失败，请检查通知权限后重试”（_fail）。这个提示在
///   scheduleDaily 返回 false 时出现，但旧代码把所有失败原因都
///   吞成一个 bool、统一显示成权限问题——而实际上 false 的来源
///   可能是 init 异常、排程抛异常，与通知权限完全无关；更严重
///   的是旧代码根本不看通知权限请求的返回结果：用户拒绝权限后
///   排程照样“成功”、开关保持开启，提醒永远不弹。用户随后去
///   系统里给了权限，开关看着开着、提醒还是不响（receiver 缺失），
///   两件事叠加就是“给权限也不好使 + 显示授权失败”。
/// - 修法：排程改返回 [ReminderScheduleResult]，明确区分
///   notificationPermissionDenied（权限被拒）与 schedulingFailed
///   （排程异常），设置页分别给不同的提示和“去设置”入口；
///   init 改为单 flight（并发调用共用一次初始化，杜绝插件
///   “Another permission request is already in progress”的
///   PlatformException——快速连点开关时旧代码会撞上这个错误，
///   直接返回 false 弹失败提示）。
/// - 正确的请求顺序（Android 13+ 通知权限 + Android 12+ 精确
///   闹钟权限）：先请求并**检查** POST_NOTIFICATIONS 的返回结果，
///   被拒就停下、明确提示、给去设置入口，绝不带着被拒的权限去
///   排程；通过后再排程。
///
/// 2026-12-12 提高提醒可靠性：Manifest 声明
/// SCHEDULE_EXACT_ALARM 与 REQUEST_IGNORE_BATTERY_OPTIMIZATIONS；
/// 每次排程前经原生通道检查 canScheduleExactAlarms 与
/// isIgnoringBatteryOptimizations，并把状态和实际模式写入日志。
/// 已授权用 exactAllowWhileIdle；未授权或状态未知时降级
/// inexactAllowWhileIdle，设置页展示状态并提供去系统设置开启的
/// 入口。若权限在检查后被撤销、精确排程抛异常，也会立即用普通
/// 模式重试，避免提醒直接丢失。电池优化豁免只降低 Doze / 待机
/// 延迟概率，不能突破用户在系统设置里“强制停止”应用的硬限制。
///
/// 所有入口都不抛异常（启动重排静默失败也不卡启动），调用方
/// （设置页）据结果回滚 UI 并提示用户，而不是静默失败。
class ReminderService {
  ReminderService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// 插件初始化单 flight：并发调用共用一次初始化，避免重复
  /// initialize / 重复弹权限框；初始化失败时置空，下次调用重试。
  static Future<bool>? _initFuture;

  /// 通知权限请求单 flight：并发调用共用一次请求，杜绝插件抛
  /// “Another permission request is already in progress”。
  static Future<bool>? _permissionFuture;

  /// 通知小图标：必须用专用的纯白剪影 drawable，绝不能用启动图标。
  /// Android 要求通知 small icon 是 alpha-only 的白色图形；
  /// 本项目之前传的是 '@mipmap/ic_launcher'（全彩 RGB 图，无透明
  /// 通道），在部分机型上渲染异常，极端情况下
  /// NotificationManager.notify() 会因小图标无效抛
  /// IllegalArgumentException——而那次调用发生在
  /// ScheduledNotificationReceiver.onReceive 里、没有任何
  /// try/catch，异常会直接杀掉 App 进程：表现为“闹钟到点通知
  /// 不出来，App 还崩溃了”。另外启动图标本身正在被反复替换，
  /// 通知图标与它解耦后不再受牵连。
  static const String notificationIcon = '@drawable/ic_notification';

  static bool _tzReady = false;

  /// 测试隔离：清掉静态初始化/权限 Future。widget 测试每个用例
  /// 都有独立 FakeAsync 区，跨用例 await 上一个区里完成的 Future
  /// 可能永远不恢复；正式运行不调用。
  @visibleForTesting
  static void resetForTesting() {
    _initFuture = null;
    _permissionFuture = null;
    _tzReady = false;
  }

  /// 初始化时区库 + 通知插件。成功返回 true；平台不可用
  /// （如测试环境）返回 false，不抛异常。
  ///
  /// [requestPermission] 为 false 时只做初始化、不弹通知权限
  /// 请求框——供应用启动时静默重排提醒用。
  static Future<bool> init({bool requestPermission = true}) async {
    AppLogger.info('reminder', 'init 开始（requestPermission=$requestPermission）');
    if (!await _ensureInitialized()) {
      AppLogger.warn('reminder', 'init 失败：通知插件初始化未成功');
      return false;
    }
    if (requestPermission) {
      final granted = await _requestPermissionChecked();
      AppLogger.info('reminder', 'init 权限请求结果：granted=$granted');
    }
    AppLogger.info('reminder', 'init 完成');
    return true;
  }

  /// 确保插件已初始化（单 flight）。失败返回 false。
  static Future<bool> _ensureInitialized() async {
    final pending = _initFuture ??= _initOnce();
    final ok = await pending;
    if (!ok) _initFuture = null;
    return ok;
  }

  static Future<bool> _initOnce() async {
    try {
      _ensureTimeZone();
      const android = AndroidInitializationSettings(notificationIcon);
      const ios = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      AppLogger.info('reminder', '插件 initialize 开始（icon=$notificationIcon）');
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: ios),
      );
      AppLogger.info('reminder', '插件 initialize 成功，本地时区=${tz.local.name}');
      return true;
    } catch (e, st) {
      AppLogger.error('reminder', '插件 initialize 失败', e, st);
      return false;
    }
  }

  /// 请求通知权限并返回**是否已授权**（Android 13+ 弹系统框；
  /// 已授权 / 已拒绝过不再询问时直接返回当前状态，不弹框）。
  /// 并发调用共用一次请求；请求本身抛异常时按“未授权”处理，
  /// 不抛给调用方。返回 null（平台没给明确结果）时按已授权处理，
  /// 不阻塞排程。
  static Future<bool> _requestPermissionChecked() async {
    final pending = _permissionFuture ??= _requestPermissionOnce();
    try {
      return await pending;
    } finally {
      _permissionFuture = null;
    }
  }

  static Future<bool> _requestPermissionOnce() async {
    try {
      AppLogger.info('reminder', '请求通知权限开始');
      final granted = await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      AppLogger.info('reminder', '通知权限请求返回：$granted');
      return granted ?? true;
    } catch (e, st) {
      AppLogger.error('reminder', '通知权限请求抛异常，按未授权处理', e, st);
      return false;
    }
  }

  /// 初始化时区数据库，并把本地时区设为设备时区。
  static void _ensureTimeZone() {
    if (_tzReady) return;
    tz.initializeTimeZones();
    tz.setLocalLocation(resolveLocalLocation());
    _tzReady = true;
  }

  /// 按设备当前时区解析出对应的 tz Location。
  ///
  /// 先试 timeZoneName 直取；取不到就按当前 UTC 偏移匹配，
  /// 优先常见地区，同偏移的时区在墙钟时间上等价（无夏令时地区
  /// 完全等价，有夏令时地区最差在切换日前后差一小时）。
  @visibleForTesting
  static tz.Location resolveLocalLocation() {
    try {
      return tz.getLocation(DateTime.now().timeZoneName);
    } catch (_) {
      // timeZoneName 是缩写（如 CST），tz 库里没有，继续往下匹配。
    }
    final offset = DateTime.now().timeZoneOffset.inMilliseconds;
    const preferred = [
      'Asia/Shanghai',
      'Asia/Taipei',
      'Asia/Hong_Kong',
      'Asia/Singapore',
      'Asia/Tokyo',
      'Asia/Seoul',
      'Europe/London',
      'Europe/Paris',
      'Europe/Berlin',
      'America/New_York',
      'America/Chicago',
      'America/Denver',
      'America/Los_Angeles',
      'Australia/Sydney',
    ];
    for (final name in preferred) {
      final loc = tz.timeZoneDatabase.locations[name];
      if (loc != null && loc.currentTimeZone.offset == offset) return loc;
    }
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == offset) return loc;
    }
    return tz.UTC;
  }

  static AndroidNotificationDetails get _dailyDetails =>
      AndroidNotificationDetails(
        'todays_daily',
        AppStrings.current.reminderChannelName,
        channelDescription: AppStrings.current.reminderChannelDesc,
        // 之前没设重要性，默认 defaultImportance：通知只静默躺在
        // 通知栏里，不响铃、不横幅、不震动。设为 high 才会响铃弹横幅。
        importance: Importance.high,
        priority: Priority.high,
      );

  /// 排程前的准备：初始化插件 → 请求并检查通知权限。
  /// 返回 (ready, permissionGranted)：ready 为 false 说明插件
  /// 不可用；permissionGranted 为 false 说明通知权限被拒，
  /// 调用方应停下并提示用户去设置里开权限，不要继续排程。
  static Future<({bool ready, bool permissionGranted})> _prepare({
    required bool requestPermission,
  }) async {
    if (!await _ensureInitialized()) {
      AppLogger.warn('reminder', '排程准备失败：插件未初始化');
      return (ready: false, permissionGranted: false);
    }
    if (!requestPermission) {
      // 启动时静默重排：不弹权限框，按已授权处理。
      AppLogger.info('reminder', '排程准备完成（静默模式，不请求权限）');
      return (ready: true, permissionGranted: true);
    }
    final granted = await _requestPermissionChecked();
    AppLogger.info('reminder', '排程准备完成：permissionGranted=$granted');
    return (ready: true, permissionGranted: granted);
  }

  /// 根据精确闹钟权限选择排程模式。状态未知时保守降级普通模式，
  /// 避免在未授权设备上直接调用 exact 排程抛异常。
  @visibleForTesting
  static ReminderAlarmMode alarmModeForStatus(
    ReminderPermissionStatus? status,
  ) {
    return status?.exactAlarmsGranted == true
        ? ReminderAlarmMode.exact
        : ReminderAlarmMode.inexact;
  }

  /// 精确排程失败时是否应立即降级重试。普通模式失败没有更低的
  /// 可靠性档位可退，继续抛给调用方按排程失败处理。
  @visibleForTesting
  static bool shouldFallbackAfterFailure(ReminderAlarmMode mode) {
    return mode == ReminderAlarmMode.exact;
  }

  /// 统一执行每日提醒和自定义通知的 zonedSchedule。
  ///
  /// 排程前读取并记录精确闹钟、电池优化状态；精确模式若因权限
  /// 刚被撤销等原因抛异常，立即以普通模式重试。返回最终实际
  /// 使用的模式。
  static Future<ReminderAlarmMode> _scheduleWithFallback({
    required String operation,
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledAt,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    final status = await getReminderPermissionStatus();
    final selectedMode = alarmModeForStatus(status);
    AppLogger.info(
      'reminder',
      '$operation 权限与模式：'
          'exactAlarmsGranted=${status?.exactAlarmsGranted ?? 'unknown'}，'
          'batteryOptimizationIgnored='
          '${status?.batteryOptimizationIgnored ?? 'unknown'}，'
          'selectedMode=${selectedMode.logName}',
    );

    Future<void> schedule(ReminderAlarmMode mode) {
      AppLogger.info(
        'reminder',
        '$operation 调用 zonedSchedule：id=$id，next=$scheduledAt，'
            'mode=${mode.logName}，'
            'dailyRepeat=${matchDateTimeComponents == DateTimeComponents.time}',
      );
      return _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduledAt,
        NotificationDetails(
          android: _dailyDetails,
          iOS: const DarwinNotificationDetails(),
        ),
        androidScheduleMode: mode.androidScheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: matchDateTimeComponents,
      );
    }

    try {
      await schedule(selectedMode);
      return selectedMode;
    } catch (e, st) {
      if (!shouldFallbackAfterFailure(selectedMode)) rethrow;
      AppLogger.warn(
        'reminder',
        '$operation 精确模式排程失败，降级普通模式重试：$e',
      );
      AppLogger.error('reminder', '$operation 精确模式排程异常详情', e, st);
      await schedule(ReminderAlarmMode.inexact);
      AppLogger.info('reminder', '$operation 已降级普通模式排程成功');
      return ReminderAlarmMode.inexact;
    }
  }

  /// 每天在 [time]（HH:mm）触发一次提醒。
  /// 成功返回 success；通知权限被拒返回
  /// notificationPermissionDenied；其他异常返回 schedulingFailed。
  /// 调用方据此给不同的提示，不要都叫“授权失败”。
  static Future<ReminderScheduleResult> scheduleDaily({
    required String time,
    required String text,
    bool requestPermission = true,
  }) async {
    AppLogger.info('reminder',
        'scheduleDaily 开始：time=$time，requestPermission=$requestPermission，textLength=${text.length}');
    final prep = await _prepare(requestPermission: requestPermission);
    if (!prep.ready) {
      AppLogger.warn('reminder', 'scheduleDaily 失败：插件未就绪');
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.schedulingFailed);
    }
    if (!prep.permissionGranted) {
      AppLogger.warn('reminder', 'scheduleDaily 失败：通知权限被拒');
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.notificationPermissionDenied);
    }
    try {
      final parts = time.split(':');
      final hour = int.tryParse(parts[0]) ?? 20;
      final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
      final scheduledAt =
          nextInstance(hour, minute, tz.TZDateTime.now(tz.local));
      final mode = await _scheduleWithFallback(
        operation: 'scheduleDaily',
        id: 1001,
        title: 'Todays',
        body: text.isEmpty ? AppStrings.current.reminderDefaultBody : text,
        scheduledAt: scheduledAt,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      AppLogger.info('reminder',
          'scheduleDaily 成功：next=$scheduledAt，mode=${mode.logName}');
      return ReminderScheduleResult.success(mode: mode);
    } catch (e, st) {
      AppLogger.error('reminder', 'scheduleDaily 排程抛异常', e, st);
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.schedulingFailed);
    }
  }

  /// 启动时调用：提醒开关开着就重新排一次（同 id 1001，幂等），
  /// 补上“应用被杀/强制停止后闹钟被清掉”的缺口；开关关着就
  /// 什么都不做。静默执行，不弹权限框、不抛异常、不卡启动。
  static Future<void> ensureScheduled({
    required bool enabled,
    required String time,
    required String text,
  }) async {
    AppLogger.info(
        'reminder', 'ensureScheduled（启动重排）：enabled=$enabled，time=$time');
    if (!enabled) {
      AppLogger.info('reminder', 'ensureScheduled 跳过：提醒未开启');
      return;
    }
    try {
      final result = await scheduleDaily(
        time: time,
        text: text,
        requestPermission: false,
      );
      AppLogger.info('reminder',
          'ensureScheduled 完成：ok=${result.ok}，failure=${result.failure}，mode=${result.mode?.logName}');
    } catch (e, st) {
      AppLogger.error('reminder', 'ensureScheduled 抛异常（已吞，不卡启动）', e, st);
      // 启动重排失败不影响进首页；用户下次进设置页拨动开关时
      // 会重新排程并按失败流程提示。
    }
  }

  /// 计算一次性自定义通知的下一次到点时间：今天的该时间已过
  /// 就排明天。只按时分选时间时用它，避免把通知排到过去。
  static DateTime nextOneOffTime({
    required int hour,
    required int minute,
    required DateTime now,
  }) {
    var scheduled = DateTime(now.year, now.month, now.day, hour, minute);
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  /// 发送一条用户自定义通知（一次性，走与每日提醒相同的渠道、
  /// 白色小图标和精确/普通闹钟模式）。
  ///
  /// [scheduledAt] 为 null 时 3 秒后弹出，方便用户确认效果；
  /// 不为 null 时按该时间弹出。标题为空时用 Todays，正文不能为空。
  /// 日志只记录标题/正文长度、时间和模式，不记录正文内容。
  static Future<ReminderScheduleResult> sendCustomNotification({
    String title = '',
    required String body,
    DateTime? scheduledAt,
  }) async {
    final trimmedTitle = title.trim();
    final trimmedBody = body.trim();
    final immediate = scheduledAt == null;
    AppLogger.info(
      'reminder',
      'sendCustomNotification 开始：immediate=$immediate，'
          'titleLength=${trimmedTitle.length}，bodyLength=${trimmedBody.length}，'
          'scheduledAt=$scheduledAt',
    );
    if (trimmedBody.isEmpty) {
      AppLogger.warn('reminder', 'sendCustomNotification 失败：正文为空');
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.schedulingFailed);
    }
    final prep = await _prepare(requestPermission: true);
    if (!prep.ready) {
      AppLogger.warn('reminder', 'sendCustomNotification 失败：插件未就绪');
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.schedulingFailed);
    }
    if (!prep.permissionGranted) {
      AppLogger.warn('reminder', 'sendCustomNotification 失败：通知权限被拒');
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.notificationPermissionDenied);
    }
    try {
      final now = tz.TZDateTime.now(tz.local);
      var when = immediate
          ? now.add(const Duration(seconds: 3))
          : tz.TZDateTime.from(scheduledAt, tz.local);
      if (!when.isAfter(now)) {
        AppLogger.warn(
          'reminder',
          'sendCustomNotification 目标时间已过，改为 3 秒后发送：when=$when',
        );
        when = now.add(const Duration(seconds: 3));
      }
      // 每条自定义通知用不同 id，避免后发的覆盖先排的；
      // 1001 固定给每日提醒，这里从时间戳派生且避开 1001。
      var id = DateTime.now().millisecondsSinceEpoch % 1000000000;
      if (id == 1001) id++;
      final mode = await _scheduleWithFallback(
        operation: 'sendCustomNotification',
        id: id,
        title: trimmedTitle.isEmpty ? 'Todays' : trimmedTitle,
        body: trimmedBody,
        scheduledAt: when,
      );
      AppLogger.info(
        'reminder',
        'sendCustomNotification 排程成功：id=$id，when=$when，'
            'mode=${mode.logName}，titleLength=${trimmedTitle.length}，'
            'bodyLength=${trimmedBody.length}',
      );
      return ReminderScheduleResult.success(mode: mode);
    } catch (e, st) {
      AppLogger.error('reminder', 'sendCustomNotification 排程抛异常', e, st);
      return const ReminderScheduleResult.failure(
          ReminderScheduleFailure.schedulingFailed);
    }
  }

  /// 下一次到点的时间：今天的该时间已过就排明天。
  @visibleForTesting
  static tz.TZDateTime nextInstance(int hour, int minute, tz.TZDateTime now) {
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  static Future<void> cancelDaily() async {
    try {
      AppLogger.info('reminder', 'cancelDaily 开始：id=1001');
      await _plugin.cancel(1001);
      AppLogger.info('reminder', 'cancelDaily 成功');
    } catch (e, st) {
      // 取消失败不影响关闭提醒的状态写入。
      AppLogger.error('reminder', 'cancelDaily 失败（已吞）', e, st);
    }
  }
}
