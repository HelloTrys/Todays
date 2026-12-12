import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// 日志级别。导出文本里统一写成 INFO / WARN / ERROR。
enum AppLogLevel { info, warn, error }

/// 最近日志的环形缓冲：只保留最后 [maxEntries] 条，超过就丢掉最旧的。
///
/// 单独拆成纯逻辑类，方便测试条数上限，不依赖文件系统。
class AppLogBuffer {
  AppLogBuffer({this.maxEntries = AppLogger.maxEntries});

  final int maxEntries;
  final List<String> _entries = <String>[];

  int get length => _entries.length;
  List<String> get entries => List<String>.unmodifiable(_entries);

  void load(Iterable<String> entries) {
    _entries
      ..clear()
      ..addAll(entries.where((e) => e.trim().isNotEmpty));
    _trim();
  }

  void add(String entry) {
    _entries.add(entry);
    _trim();
  }

  void clear() => _entries.clear();

  String exportText() => _entries.join('\n');

  void _trim() {
    final overflow = _entries.length - maxEntries;
    if (overflow > 0) {
      _entries.removeRange(0, overflow);
    }
  }
}

/// 隐藏导出入口的连点计数：关于卡片头部连续点超过 5 次
/// （即第 6 次）才触发导出。计数逻辑本身不做 UI 提示；
/// 设置页从第 3 次起显示还差几次，让用户知道点击已被计入。
class LogExportTapCounter {
  LogExportTapCounter({
    this.requiredTaps = 6,
    this.window = const Duration(seconds: 3),
  });

  /// 需要点到的次数：用户要求“大于 5 次”，所以第 6 次触发。
  final int requiredTaps;

  /// 连点窗口：两次点击间隔太久就重新计数，避免日常误触累积。
  final Duration window;

  int _count = 0;
  DateTime? _lastTapAt;

  int get count => _count;

  /// 记录一次点击；返回 true 表示这次点击应触发日志导出。
  bool registerTap([DateTime? now]) {
    final at = now ?? DateTime.now();
    final last = _lastTapAt;
    if (last == null || at.difference(last) > window) {
      _count = 0;
    }
    _lastTapAt = at;
    _count++;
    if (_count >= requiredTaps) {
      _count = 0;
      _lastTapAt = null;
      return true;
    }
    return false;
  }

  void reset() {
    _count = 0;
    _lastTapAt = null;
  }
}

/// 日志导出的结果（设置页据此提示成功 / 取消 / 失败）。
enum LogExportResult { saved, cancelled, failed }

/// 应用内日志系统：默认自动记录，排查通知不响等问题时导出给开发者看。
///
/// 设计要点：
/// - 只保留最近 [maxEntries] 条（1000 条够覆盖多次启动、权限请求、
///   排程与自定义通知），环形覆盖最旧的，不会无限增长；
/// - 持久化到应用支持目录的 `todays_logs.txt`，重启后仍能导出
///   之前的日志；每次写入都走串行队列并原子替换文件；
/// - 所有入口都不抛异常：日志系统本身绝不能影响启动和提醒排程；
/// - 不记录日记正文等隐私内容，只记事件、结果与错误。
class AppLogger {
  AppLogger._();

  /// 最多保留的日志条数。
  static const int maxEntries = 1000;

  static const String _fileName = 'todays_logs.txt';

  static final AppLogBuffer _buffer = AppLogBuffer();
  static Directory? _directory;
  static Future<void>? _initFuture;
  static Future<void> _writeQueue = Future<void>.value();
  static bool _initialized = false;

  @visibleForTesting
  static int get entryCount => _buffer.length;

  /// 初始化：读回上次的日志（并按上限裁剪），之后的新日志会
  /// 接着往后记。失败时静默降级为仅内存记录，不影响应用启动。
  ///
  /// [directory] 仅供测试注入临时目录；正式运行用应用支持目录。
  static Future<void> initialize({Directory? directory}) {
    return _initFuture ??= _initialize(directory);
  }

  static Future<void> _initialize(Directory? directory) async {
    try {
      _directory = directory ?? await getApplicationSupportDirectory();
      final file = _logFile;
      if (file != null && await file.exists()) {
        final existing = await file.readAsLines();
        // 初始化完成前若已有日志进缓冲（极早期事件），把旧日志
        // 放在前面、早期日志接在后面，再统一裁剪到上限。
        final early = List<String>.of(_buffer.entries);
        _buffer.load(<String>[...existing, ...early]);
      }
    } catch (_) {
      // 读不到旧日志就从空开始；日志不能挡住启动。
    }
    _initialized = true;
    info('app', '日志系统已启动（最多保留 $maxEntries 条）');
    await flush();
  }

  static File? get _logFile {
    final dir = _directory;
    if (dir == null) return null;
    return File('${dir.path}${Platform.pathSeparator}$_fileName');
  }

  static void info(String category, String message) =>
      _log(AppLogLevel.info, category, message);

  static void warn(String category, String message,
          [Object? error, StackTrace? stackTrace]) =>
      _log(AppLogLevel.warn, category, message, error, stackTrace);

  static void error(String category, String message,
          [Object? error, StackTrace? stackTrace]) =>
      _log(AppLogLevel.error, category, message, error, stackTrace);

  static void _log(
    AppLogLevel level,
    String category,
    String message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    try {
      final now = DateTime.now();
      final ts = '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}:'
          '${now.second.toString().padLeft(2, '0')}.'
          '${now.millisecond.toString().padLeft(3, '0')}';
      final levelName = switch (level) {
        AppLogLevel.info => 'INFO',
        AppLogLevel.warn => 'WARN',
        AppLogLevel.error => 'ERROR',
      };
      final buffer = StringBuffer()
        ..write('$ts [$levelName] [$category] ${_oneLine(message)}');
      if (error != null) {
        buffer.write(' | error: ${_oneLine(error.toString())}');
      }
      if (stackTrace != null) {
        final lines = stackTrace
            .toString()
            .split('\n')
            .where((l) => l.trim().isNotEmpty)
            .take(20);
        for (final line in lines) {
          buffer.write('\n    ${_oneLine(line)}');
        }
      }
      _buffer.add(buffer.toString());
      _schedulePersist();
    } catch (_) {
      // 日志本身出问题时静默放弃这一条，绝不影响业务流程。
    }
  }

  static String _oneLine(String text) =>
      text.replaceAll('\r', ' ').replaceAll('\n', ' ').trim();

  /// 把当前缓冲串行写回文件（整文件重写 + 临时文件原子替换，
  /// 保证文件里也只有最近 [maxEntries] 条）。
  static void _schedulePersist() {
    if (!_initialized && _directory == null) return;
    _writeQueue = _writeQueue.then((_) async {
      try {
        final file = _logFile;
        if (file == null) return;
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString('${_buffer.exportText()}\n', flush: true);
        await tmp.rename(file.path);
      } catch (_) {
        // 写盘失败只丢持久化，内存里仍可导出。
      }
    });
  }

  /// 等待已排队的写盘完成（导出前调用，确保拿到最新日志）。
  static Future<void> flush() async {
    try {
      await _writeQueue;
    } catch (_) {
      // 队列里每一步都已吞异常，这里只是兜底。
    }
  }

  /// 当前最近日志的完整文本（导出用）。
  static Future<String> exportText() async {
    await flush();
    final header = 'Todays 日志导出\n'
        '导出时间：${DateTime.now().toIso8601String()}\n'
        '条数：${_buffer.length}（最多保留 $maxEntries 条）\n'
        '----------------------------------------\n';
    return '$header${_buffer.exportText()}\n';
  }

  @visibleForTesting
  static Future<void> resetForTesting() async {
    await flush();
    _buffer.clear();
    _directory = null;
    _initFuture = null;
    _writeQueue = Future<void>.value();
    _initialized = false;
  }
}

/// 通过系统文件管理器（Android SAF 的 ACTION_CREATE_DOCUMENT）
/// 把日志保存到用户自己选择的位置。
///
/// 原生实现见 MainActivity.kt 的 `todays/log_export` 通道；
/// iOS 无对应实现时返回 failed，Dart 侧吞掉一切异常不崩。
Future<LogExportResult> exportLogsToUserChosenFile() async {
  const channel = MethodChannel('todays/log_export');
  try {
    AppLogger.info('log_export', '用户触发日志导出，准备打开系统文件管理器');
    final text = await AppLogger.exportText();
    final now = DateTime.now();
    final stamp = '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    final result = await channel.invokeMethod<String>(
      'createDocument',
      <String, Object?>{
        'fileName': 'todays_logs_$stamp.txt',
        'content': text,
      },
    );
    final mapped = switch (result) {
      'saved' => LogExportResult.saved,
      'cancelled' => LogExportResult.cancelled,
      _ => LogExportResult.failed,
    };
    AppLogger.info('log_export', '日志导出结果：${mapped.name}');
    return mapped;
  } catch (e, st) {
    AppLogger.error('log_export', '日志导出失败', e, st);
    return LogExportResult.failed;
  }
}
