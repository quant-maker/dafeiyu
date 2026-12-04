/// 作品（小游戏）的本地仓库：索引一段 JSON，每个作品的 HTML 单独一个键。
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'game.dart';

const String kGameIndexKey = 'feiyu.games.v1';

String gameHtmlKey(String id) => 'feiyu.game.html.$id';

class GameStore {
  GameStore({SharedPreferences? prefs}) : _prefs = prefs;

  SharedPreferences? _prefs;

  Future<SharedPreferences> _open() async => _prefs ??= await SharedPreferences.getInstance();

  /// 新的排前面。
  Future<List<Game>> list() async {
    final SharedPreferences prefs = await _open();
    final List<Game> games = <Game>[];
    for (final Map<String, Object?> meta in gameMetaRows(prefs.getString(kGameIndexKey) ?? '')) {
      final String html = prefs.getString(gameHtmlKey('${meta['id']}')) ?? '';
      final Game? game = Game.fromJson(meta, html);
      if (game != null) games.add(game);
    }
    games.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return games;
  }

  /// [id] 给了就是改那一份（版本迭代），不给就是新建。
  ///
  /// 主人玩过给反馈时，她要改的是同一份，而不是丢一个新的在旁边。
  Future<Game?> save({
    required String title,
    required String html,
    String note = '',
    String? id,
  }) async {
    final String cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return null;
    final String body = Game.wrap(html);
    if (body.trim().isEmpty) return null;
    final SharedPreferences prefs = await _open();
    final List<Map<String, Object?>> metas = gameMetaRows(prefs.getString(kGameIndexKey) ?? '');
    final String? keep = id?.trim();
    if (keep != null && keep.isNotEmpty) {
      var found = false;
      for (final Map<String, Object?> row in metas) {
        if ('${row['id']}' != keep) continue;
        found = true;
        final DateTime created = (row['createdAt'] as num?) == null
            ? DateTime.now()
            : DateTime.fromMillisecondsSinceEpoch((row['createdAt'] as num).toInt());
        final Game revised = Game(
          id: keep,
          title: cleanTitle,
          html: body,
          note: note.trim(),
          createdAt: created,
        );
        row['title'] = revised.title;
        row['note'] = revised.note;
        row['updatedAt'] = DateTime.now().millisecondsSinceEpoch;
        await prefs.setString(kGameIndexKey, jsonEncode(metas));
        await prefs.setString(gameHtmlKey(keep), body);
        return revised;
      }
      if (!found) return null; // id 对不上就别偷偷新建一份
    }
    final String fresh = 'g${DateTime.now().microsecondsSinceEpoch}';
    final Game game = Game(
      id: fresh,
      title: cleanTitle,
      html: body,
      note: note.trim(),
      createdAt: DateTime.now(),
    );
    metas.insert(0, game.toJson());
    await prefs.setString(kGameIndexKey, jsonEncode(metas));
    await prefs.setString(gameHtmlKey(fresh), body);
    return game;
  }

  Future<void> remove(String id) async {
    final SharedPreferences prefs = await _open();
    final List<Map<String, Object?>> metas = <Map<String, Object?>>[
      for (final Map<String, Object?> row in gameMetaRows(prefs.getString(kGameIndexKey) ?? ''))
        if ('${row['id']}' != id) row,
    ];
    await prefs.setString(kGameIndexKey, jsonEncode(metas));
    await prefs.remove(gameHtmlKey(id));
  }
}

/// 索引是模型/老版本写下的，坏一行不该让整个列表消失。
List<Map<String, Object?>> gameMetaRows(String raw) {
  if (raw.trim().isEmpty) return <Map<String, Object?>>[];
  try {
    final Object? decoded = jsonDecode(raw);
    if (decoded is! List) return <Map<String, Object?>>[];
    return <Map<String, Object?>>[
      for (final Object? row in decoded)
        if (row is Map) row.map((Object? k, Object? v) => MapEntry<String, Object?>('$k', v)),
    ];
  } catch (_) {
    return <Map<String, Object?>>[];
  }
}
