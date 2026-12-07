import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// 每日一句加载器：内置语录按「年积日」轮换，保证同一天固定一句。
class DailyQuoteLoader {
  DailyQuoteLoader._();

  static List<String>? _cache;

  static Future<String> loadForToday() async {
    _cache ??= await _load();
    if (_cache == null || _cache!.isEmpty) return '';
    final now = DateTime.now();
    final dayOfYear =
        now.difference(DateTime(now.year, 1, 1)).inDays;
    return _cache![dayOfYear % _cache!.length];
  }

  static Future<List<String>> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/quotes.json');
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => e.toString()).toList();
    } catch (_) {
      return const ['今天，是新的一天。'];
    }
  }
}
