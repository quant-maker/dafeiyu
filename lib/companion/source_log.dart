import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 她读过的一条东西：标题、真地址、摘要（或正文开头）、当时搜的什么、什么时候。
class SourceNote {
  const SourceNote({
    required this.title,
    required this.url,
    required this.snippet,
    required this.query,
    required this.at,
  });

  final String title;
  final String url;
  final String snippet;
  final String query;
  final DateTime at;

  Map<String, dynamic> toJson() => <String, dynamic>{
        't': title,
        'u': url,
        's': snippet,
        'q': query,
        'at': at.toIso8601String(),
      };

  static SourceNote? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Map<String, dynamic> j = raw.cast<String, dynamic>();
    final String url = (j['u'] ?? '').toString().trim();
    final String title = (j['t'] ?? '').toString().trim();
    if (url.isEmpty && title.isEmpty) return null;
    return SourceNote(
      title: title,
      url: url,
      snippet: (j['s'] ?? '').toString(),
      query: (j['q'] ?? '').toString(),
      at: DateTime.tryParse((j['at'] ?? '').toString()) ?? DateTime.now(),
    );
  }

  /// 给人看的一行：标题、来源、时间、地址。
  String get label {
    final String when =
        '${at.month}-${at.day.toString().padLeft(2, '0')} ${at.hour.toString().padLeft(2, '0')}:'
        '${at.minute.toString().padLeft(2, '0')}';
    final String head = title.isEmpty ? url : title;
    return '· $head（$when）${url.isEmpty ? '' : '\n  $url'}';
  }
}

/// 她查过、读过的东西，留一份在本机，好让她回头对得上账。
///
/// 这解决的问题很具体：她会说出一个数字（比如「16.9%」），过两轮却找不回
/// 原文，只能说「我确实见过但复现不出来」。搜索线路本来就不稳，靠再搜一遍
/// 靠不住；把每条结果连摘要在本地留档，回头 `recall_sources` 就能查。
///
/// 只存标题/地址/摘要/查询词，不存整页正文，也不含主人的聊天内容。
class SourceLog {
  SourceLog._(this._items);

  factory SourceLog.empty() => SourceLog._(<SourceNote>[]);

  static const String key = 'feiyu.sources.v1';
  static const int maxItems = 240;

  final List<SourceNote> _items;

  /// 新的在前。
  List<SourceNote> get items => List<SourceNote>.unmodifiable(_items);

  int get length => _items.length;

  static Future<SourceLog> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(key);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final items = decoded
              .map(SourceNote.fromJson)
              .whereType<SourceNote>()
              .toList()
            ..sort((a, b) => b.at.compareTo(a.at));
          if (items.length > maxItems) items.removeRange(maxItems, items.length);
          return SourceLog._(items);
        }
      }
    } catch (_) {
      // 存坏了就当空的，搜索本身不受影响。
    }
    return SourceLog.empty();
  }

  /// 记一批。地址重复的覆盖旧的那条（标题/摘要可能后来才拿到更全的）。
  /// 返回真正新进来的条数。
  Future<int> remember(Iterable<SourceNote> incoming) async {
    final Map<String, SourceNote> byUrl = <String, SourceNote>{
      for (final n in _items) if (n.url.isNotEmpty) n.url: n,
    };
    var added = 0;
    for (final note in incoming) {
      final String url = note.url.trim();
      if (url.isEmpty && note.title.trim().isEmpty) continue;
      if (url.isEmpty) {
        _items.add(note);
        added++;
        continue;
      }
      final SourceNote? old = byUrl[url];
      if (old == null) {
        added++;
      } else if (note.snippet.length <= old.snippet.length &&
          note.title.length <= old.title.length) {
        continue; // 没带来更多信息，别白写一遍
      }
      byUrl[url] = note;
      _items.removeWhere((n) => n.url == url);
      _items.add(note);
    }
    if (added > 0 || _items.length > maxItems) {
      _items.sort((a, b) => b.at.compareTo(a.at));
      if (_items.length > maxItems) {
        _items.removeRange(maxItems, _items.length);
      }
      await _persist();
    }
    return added;
  }

  /// 按相关度找。中文没有空格，所以除了分词还按二元组比一遍：
  /// 「算力信用次贷」这种连写的词，也能对上正文里分开出现的「算力」「次贷」。
  List<SourceNote> find(String query, {int limit = 8}) {
    final String needle = query.toLowerCase().trim();
    if (needle.isEmpty) return const <SourceNote>[];
    final List<({SourceNote note, int score})> scored = <({SourceNote note, int score})>[];
    for (final note in _items) {
      final int score = _score(note, needle);
      if (score >= 2) scored.add((note: note, score: score));
    }
    scored.sort((a, b) {
      final int byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : b.note.at.compareTo(a.note.at);
    });
    return scored.take(limit).map((e) => e.note).toList();
  }

  static int _score(SourceNote note, String needle) {
    final String hay =
        '${note.title} ${note.snippet} ${note.url} ${note.query}'.toLowerCase();
    var score = 0;
    if (hay.contains(needle)) score += 6;
    for (final token in needle.split(RegExp(r'[\s,，、。;；:：!！?？/()（）\[\]"“”]+'))) {
      if (token.isNotEmpty && hay.contains(token)) score += 2;
    }
    final String joined = needle.replaceAll(RegExp(r'\s+'), '');
    if (joined.length >= 2) {
      for (var i = 0; i + 1 < joined.length; i++) {
        if (hay.contains(joined.substring(i, i + 2))) score += 1;
      }
    }
    return score;
  }

  Future<void> clear() async {
    _items.clear();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(
        key,
        jsonEncode(_items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // 尽力而为：写不进去也不该挡住搜索。
    }
  }
}
