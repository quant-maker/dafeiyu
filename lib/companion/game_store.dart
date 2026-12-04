/// 作品（小游戏）的本地仓库：索引一段 JSON，每个作品的 HTML 单独一个键。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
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
  ///
  /// 但模型不一定听话——它经常懒得带 id，于是「改一版」变成「列表里多一件」。
  /// 所以这里补一道：**没带 id 时，如果标题和已有某件一样，就当改那一件。**
  /// 主人看到的才是「改好了」，不是「怎么又来了一个」。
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
    String? keep = id?.trim();
    if (keep == null || keep.isEmpty) {
      // 没带 id：按标题认领。同名就是同一件作品在迭代。
      final String wanted = _normalizeTitle(cleanTitle);
      for (final Map<String, Object?> row in metas) {
        if (_normalizeTitle('${row['title'] ?? ''}') == wanted) {
          keep = '${row['id']}';
          debugPrint('[feiyu] game save: id 缺失，按标题认领 ${row['id']}');
          break;
        }
      }
    }
    if (keep != null && keep.isNotEmpty) {
      var found = false;
      for (final Map<String, Object?> row in metas) {
        if ('${row['id']}' != keep) continue;
        found = true;
        final DateTime created = (row['createdAt'] as num?) == null
            ? DateTime.now()
            : DateTime.fromMillisecondsSinceEpoch((row['createdAt'] as num).toInt());
        final int revision = ((row['revision'] as num?)?.toInt() ?? 1) + 1;
        final Game revised = Game(
          id: keep,
          title: cleanTitle,
          html: body,
          note: note.trim(),
          createdAt: created,
          revision: revision,
        );
        row['title'] = revised.title;
        row['note'] = revised.note;
        row['revision'] = revision;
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
      revision: 1,
    );
    metas.insert(0, game.toJson());
    await prefs.setString(kGameIndexKey, jsonEncode(metas));
    await prefs.setString(gameHtmlKey(fresh), body);
    return game;
  }

  /// 清理历史上「改一版就多一件」留下的重复：同名只留最新的那一份。
  ///
  /// 之前没带 id 的改版全变成了新条目，列表里会堆成一片同名作品。
  /// 这里按标题分组，保留最新的（同时间就看版本号），其它连 HTML 一起删掉。
  /// 返回删掉的数量。
  Future<int> mergeSameTitle() async {
    final SharedPreferences prefs = await _open();
    final List<Map<String, Object?>> metas =
        gameMetaRows(prefs.getString(kGameIndexKey) ?? '');
    if (metas.length < 2) return 0;

    // 每组按「新的在前」排好，第一份留下。
    final Map<String, List<Map<String, Object?>>> groups =
        <String, List<Map<String, Object?>>>{};
    for (final Map<String, Object?> row in metas) {
      final String key = _normalizeTitle('${row['title'] ?? ''}');
      groups.putIfAbsent(key, () => <Map<String, Object?>>[]).add(row);
    }

    int removed = 0;
    final Set<String> drop = <String>{};
    for (final List<Map<String, Object?>> rows in groups.values) {
      if (rows.length < 2) continue;
      rows.sort((Map<String, Object?> a, Map<String, Object?> b) {
        final int ai = (a['updatedAt'] as num?)?.toInt() ?? 0;
        final int bi = (b['updatedAt'] as num?)?.toInt() ?? 0;
        if (ai != bi) return bi.compareTo(ai);
        final int ac = (a['createdAt'] as num?)?.toInt() ?? 0;
        final int bc = (b['createdAt'] as num?)?.toInt() ?? 0;
        return bc.compareTo(ac);
      });
      for (final Map<String, Object?> stale in rows.skip(1)) {
        drop.add('${stale['id']}');
        removed++;
      }
    }
    if (removed == 0) return 0;

    final List<Map<String, Object?>> kept = <Map<String, Object?>>[
      for (final Map<String, Object?> row in metas)
        if (!drop.contains('${row['id']}')) row,
    ];
    await prefs.setString(kGameIndexKey, jsonEncode(kept));
    for (final String id in drop) {
      await prefs.remove(gameHtmlKey(id));
    }
    debugPrint('[feiyu] merged $removed duplicate work(s)');
    return removed;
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

/// 认领用的标题比较：去空格、忽略大小写，全角空格也算。
String _normalizeTitle(String raw) =>
    raw.replaceAll(RegExp(r'[\s\u3000]+'), '').toLowerCase();
