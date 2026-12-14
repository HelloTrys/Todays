import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:todays/domain/entities/diary_entry.dart';
import 'package:todays/domain/entities/mood_and_more.dart';
import 'package:todays/domain/repositories/repositories.dart';
import 'package:todays/plugins/api/permissions.dart';
import 'package:todays/plugins/api/plugin_network.dart';
import 'package:todays/plugins/manager/plugin_host.dart';
import 'package:todays/plugins/runtime/plugin_bridge_codec.dart';
import 'package:todays/plugins/runtime/runtime_adapter.dart';

void main() {
  group('插件桥接编解码', () {
    test('QuickJS 已解码的 Map 归一化为 JSON（storage.get 回归）', () {
      // flutter_js 通道先 jsonDecode 再回调，旧代码 toString() 得到
      // {id: c1, method: storage.get, args: {key: aiConfig}} 后
      // jsonDecode 抛 FormatException，插件第一次调用就断桥。
      final payload = normalizePluginMessagePayload({
        'id': 'c1',
        'method': 'storage.get',
        'args': {'key': 'aiConfig'},
      });
      final request = decodePluginRequest(payload);
      expect(request['id'], 'c1');
      expect(request['method'], 'storage.get');
      expect((request['args'] as Map)['key'], 'aiConfig');
    });

    test('JSON 字符串与已解码 Map 两种请求形态都接受', () {
      const raw =
          '{"id":"c2","method":"diary.get","args":{"start":"2026-01-01"}}';
      expect(decodePluginRequest(raw)['method'], 'diary.get');
      expect(
        decodePluginRequest(jsonDecode(raw))['method'],
        'diary.get',
      );
      expect(normalizePluginMessagePayload(raw), raw);
    });

    test('evaluate 返回值归一化：JSON 字符串/Map/null/普通字符串', () {
      expect(decodePluginEvalValue('{"source":"ai"}'), {'source': 'ai'});
      expect(decodePluginEvalValue('[1,2]'), [1, 2]);
      expect(decodePluginEvalValue({'a': 1}), {'a': 1});
      expect(decodePluginEvalValue(null), isNull);
      expect(decodePluginEvalValue('null'), isNull);
      expect(decodePluginEvalValue('普通文本'), '普通文本');
    });
  });

  test('ai-year-review 全流程：配置/日记/心情/mock fetch/保存报告', () async {
    final settings = _MemorySettings({
      'plugin:ai-year-review:aiConfig': jsonEncode({
        'endpoint': 'https://api.example.com/v1/chat/completions',
        'apiKey': 'test-key',
        'model': 'test-model',
      }),
    });
    final diaryRepo = _FakeDiaryRepository();
    PluginHttpRequest? captured;
    final runtime = _FakeJsRuntime();
    final host = PluginHost(
      plugin: PluginInfo(
        id: 'ai-year-review',
        name: 'AI 年度生活分析',
        version: '1.1.0',
        author: 'Todays',
        description: '',
        entryPath: 'ai-year-review.js',
        enabled: true,
        installedAt: DateTime(2026, 12, 13),
      ),
      grantedPermissions: const {
        PluginPermission.diaryRead,
        PluginPermission.diaryCreate,
        PluginPermission.moodRead,
        PluginPermission.storage,
        PluginPermission.network,
      },
      diaryRepository: diaryRepo,
      moodRepository: _FakeMoodRepository(),
      settingsRepository: settings,
      runtimeFactory: () => runtime,
      confirmNetworkHost: (_) async => true,
      sourceLoader: (_) async => _pluginSource,
      networkTransport: (req) async {
        captured = req;
        return PluginHttpResponse(
          status: 200,
          headers: const {'content-type': 'application/json'},
          body: jsonEncode({
            'choices': [
              {
                'message': {'content': 'AI 年度报告正文'},
              },
            ],
          }),
        );
      },
      networkResolver: (_) async => [InternetAddress('93.184.216.34')],
    );

    final result = await host.run();

    expect(result, isA<Map>());
    expect(result['source'], 'ai');
    expect(result['report'], 'AI 年度报告正文');
    expect(result['diaryCount'], 2);
    expect(result['moodDays'], 2);
    expect(result['savedDiaryId'], 99);
    // 调用顺序与 ai-year-review.js 的 main() 一致，storage.get 打头。
    expect(runtime.methods, [
      'storage.get',
      'diary.get',
      'mood.get',
      'mood.types',
      'network.request',
      'diary.create',
      'storage.set',
    ]);
    // mock fetch 收到配置里的 endpoint/model 与鉴权头。
    expect(captured?.uri.toString(),
        'https://api.example.com/v1/chat/completions');
    expect(captured?.headers['Authorization'], 'Bearer test-key');
    final sentBody =
        jsonDecode(utf8.decode(captured!.bodyBytes)) as Map<String, dynamic>;
    expect(sentBody['model'], 'test-model');
    // 报告已保存为日记，lastRunYear 已写入插件存储。
    expect(diaryRepo.createdTitle, '2026 年度生活分析');
    expect(diaryRepo.createdContent, 'AI 年度报告正文');
    expect(settings.map['plugin:ai-year-review:lastRunYear'], '2026');
    // 日志里不再有 FormatException / 超时。
    final joinedLog = host.log.join('\n');
    expect(joinedLog.contains('FormatException'), isFalse);
    expect(joinedLog.contains('超时'), isFalse);
    // 每步 Host API 都有进度日志，轮询泵送了微任务。
    expect(joinedLog.contains('Host API storage.get 开始'), isTrue);
    expect(joinedLog.contains('Host API network.request 完成'), isTrue);
    expect(runtime.pumpCount, greaterThan(0));
  });

  test('插件挂死硬超时：main 永不返回也在上限内结束并记进度', () async {
    final progress = <String>[];
    final host = PluginHost(
      plugin: PluginInfo(
        id: 'hang',
        name: 'hang',
        version: '1',
        author: '',
        description: '',
        entryPath: 'hang.js',
        enabled: true,
        installedAt: DateTime(2026, 12, 13),
      ),
      grantedPermissions: const {PluginPermission.network},
      diaryRepository: _FakeDiaryRepository(),
      moodRepository: _FakeMoodRepository(),
      settingsRepository: _MemorySettings({}),
      runtimeFactory: () => _HangingJsRuntime(),
      sourceLoader: (_) async => 'async function main() {}',
      onProgress: progress.add,
      runTimeoutOverride: const Duration(seconds: 1),
    );
    final sw = Stopwatch()..start();
    final result = await host.run();
    expect(result, isNull);
    expect(sw.elapsed, lessThan(const Duration(seconds: 6)));
    expect(progress.join('\n').contains('main() 已启动'), isTrue);
    expect(host.log.join('\n').contains('超时'), isTrue);
  });

  test('插件运行可取消：cancel 后立即结束', () async {
    final host = PluginHost(
      plugin: PluginInfo(
        id: 'hang',
        name: 'hang',
        version: '1',
        author: '',
        description: '',
        entryPath: 'hang.js',
        enabled: true,
        installedAt: DateTime(2026, 12, 13),
      ),
      grantedPermissions: const {PluginPermission.network},
      diaryRepository: _FakeDiaryRepository(),
      moodRepository: _FakeMoodRepository(),
      settingsRepository: _MemorySettings({}),
      runtimeFactory: () => _HangingJsRuntime(),
      sourceLoader: (_) async => 'async function main() {}',
      runTimeoutOverride: const Duration(seconds: 30),
    );
    final future = host.run();
    await Future.delayed(const Duration(milliseconds: 300));
    host.cancel();
    final result = await future.timeout(const Duration(seconds: 5));
    expect(result, isNull);
    expect(host.log.join('\n').contains('已取消'), isTrue);
  });
}

const _pluginSource = '''
// @id ai-year-review
async function main() {
  var saved = await Todays.storageGet('aiConfig');
  var diaries = await Todays.getDiaries({ start: '2026-01-01', end: '2026-12-31' });
  var moods = await Todays.getMoods({ start: '2026-01-01', end: '2026-12-31' });
  var types = await Todays.getMoodTypes();
  var resp = await Todays.fetch(cfg.endpoint, { method: 'POST' });
  var id = await Todays.createDiary({ title: '2026 年度生活分析' });
  await Todays.storageSet('lastRunYear', '2026');
  return { source: 'ai' };
}
''';

/// 模拟 flutter_js QuickJS 运行时在桥接层的真实行为：
/// - JS sendMessage 的 JSON 被通道先 jsonDecode 成 Map 再回调，
///   适配层用 [normalizePluginMessagePayload] 归一化后交给宿主；
/// - 宿主用 __todaysResolve(id, resultJson) 回填 Promise；
/// - main() 的步骤与 ai-year-review.js 一致，逐步 await 宿主响应。
class _FakeJsRuntime implements JsRuntimeAdapter {
  Future<String?> Function(String payload)? _handler;
  final List<String> methods = [];
  final Map<String, Completer<dynamic>> _pending = {};
  int _seq = 0;
  String? _resultJson;
  String? _error;

  @override
  void onMessage(
      String channel, Future<String?> Function(String payload) handler) {
    _handler = handler;
  }

  Future<dynamic> _call(String method, Map<String, dynamic> args) async {
    methods.add(method);
    final id = 'c${++_seq}';
    final completer = Completer<dynamic>();
    _pending[id] = completer;
    // 与 QuickJS 通道一致：先把 JS 的 JSON 字符串解码成 Map，
    // 再经适配层归一化为 JSON 字符串交给宿主。
    final decodedByChannel =
        jsonDecode(jsonEncode({'id': id, 'method': method, 'args': args}));
    unawaited(_handler!(normalizePluginMessagePayload(decodedByChannel)));
    return completer.future;
  }

  Future<void> _runMain() async {
    try {
      final saved = await _call('storage.get', {'key': 'aiConfig'});
      final cfg = jsonDecode(saved as String) as Map<String, dynamic>;
      final diaries =
          await _call('diary.get', {'start': '2026-01-01', 'end': '2026-12-31'})
              as List;
      final moods =
          await _call('mood.get', {'start': '2026-01-01', 'end': '2026-12-31'})
              as List;
      await _call('mood.types', {});
      final resp = await _call('network.request', {
        'url': cfg['endpoint'],
        'method': 'POST',
        'headers': {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${cfg['apiKey']}',
        },
        'body': jsonEncode({
          'model': cfg['model'],
          'messages': [
            {'role': 'user', 'content': '分析这一年（${diaries.length} 篇日记）'},
          ],
        }),
        'timeoutMs': null,
      }) as Map;
      final data = jsonDecode(resp['body'] as String) as Map<String, dynamic>;
      final report =
          ((data['choices'] as List).first as Map)['message']['content'];
      final savedId = await _call('diary.create', {
        'title': '2026 年度生活分析',
        'content': report,
        'entryDate': '2026-12-31',
        'tags': ['年度回顾', 'AI分析'],
      });
      await _call('storage.set', {'key': 'lastRunYear', 'value': '2026'});
      _resultJson = jsonEncode({
        'title': '2026 年度生活分析',
        'source': 'ai',
        'diaryCount': diaries.length,
        'moodDays': moods.length,
        'savedDiaryId': savedId,
        'report': report,
      });
    } catch (e) {
      _error = e.toString();
    }
  }

  static final _resolvePattern = RegExp(
      r'^__todays(Resolve|Reject)\(("(?:\\.|[^"\\])*"),\s*("(?:\\.|[^"\\])*")\)$');

  @override
  Future<dynamic> evaluate(String code,
      {Duration timeout = const Duration(seconds: 10)}) async {
    final resolve = _resolvePattern.firstMatch(code.trim());
    if (resolve != null) {
      final id = jsonDecode(resolve.group(2)!) as String;
      final payload = jsonDecode(resolve.group(3)!) as String;
      final completer = _pending.remove(id);
      if (resolve.group(1) == 'Resolve') {
        completer?.complete(jsonDecode(payload));
      } else {
        completer?.completeError(Exception(payload));
      }
      return null;
    }
    if (code.startsWith('main()')) {
      unawaited(_runMain());
      return null;
    }
    if (code == '__todaysError') return _error;
    if (code == '__todaysResult') {
      // 与适配层一致：JSON 字符串解码为 Map 后返回宿主。
      return decodePluginEvalValue(_resultJson);
    }
    // prelude 与插件源码：假运行时不执行 JS，只记录。
    return null;
  }

  int pumpCount = 0;
  @override
  void pumpPendingJobs() => pumpCount++;

  @override
  void dispose() {}
}

/// 模拟真机挂死：main 永不返回结果（Promise 续体不运行）。
class _HangingJsRuntime implements JsRuntimeAdapter {
  int pumpCount = 0;
  @override
  void onMessage(
      String channel, Future<String?> Function(String payload) handler) {}
  @override
  Future<dynamic> evaluate(String code,
          {Duration timeout = const Duration(seconds: 10)}) async =>
      null;
  @override
  void pumpPendingJobs() => pumpCount++;
  @override
  void dispose() {}
}

class _MemorySettings implements SettingsRepository {
  _MemorySettings(this.map);
  final Map<String, String> map;
  @override
  Future<String?> get(String key) async => map[key];
  @override
  Future<void> set(String key, String value) async => map[key] = value;
  @override
  Future<void> delete(String key) async => map.remove(key);
}

class _FakeDiaryRepository implements DiaryRepository {
  String? createdTitle;
  String? createdContent;

  @override
  Future<List<DiaryEntry>> getEntriesInRange(
          DateTime start, DateTime end) async =>
      [
        DiaryEntry(
          id: 1,
          title: '年初',
          content: '新年第一篇',
          entryDate: DateTime(2026, 1, 1),
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 1),
          tags: const ['生活'],
        ),
        DiaryEntry(
          id: 2,
          title: '年末',
          content: '这一年过得很快',
          entryDate: DateTime(2026, 12, 1),
          createdAt: DateTime(2026, 12, 1),
          updatedAt: DateTime(2026, 12, 1),
          tags: const ['感悟'],
        ),
      ];

  @override
  Future<int> createEntry({
    required String title,
    required String content,
    required DateTime entryDate,
    List<String> tags = const [],
    List<String> imagePaths = const [],
  }) async {
    createdTitle = title;
    createdContent = content;
    return 99;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeMoodRepository implements MoodRepository {
  @override
  Future<List<DailyMood>> getMoodsInRange(DateTime start, DateTime end) async =>
      [
        DailyMood(
          id: 1,
          date: DateTime(2026, 1, 1),
          moodTypeId: 'happy',
          updatedAt: DateTime(2026, 1, 1),
        ),
        DailyMood(
          id: 2,
          date: DateTime(2026, 12, 1),
          moodTypeId: 'calm',
          updatedAt: DateTime(2026, 12, 1),
        ),
      ];

  @override
  Future<List<MoodType>> getMoodTypes() async => const [
        MoodType(
            id: 'happy',
            name: '开心',
            colorValue: 0xFFFFCC00,
            iconName: 'happy',
            isCustom: false),
        MoodType(
            id: 'calm',
            name: '平静',
            colorValue: 0xFF66CCFF,
            iconName: 'calm',
            isCustom: false),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
