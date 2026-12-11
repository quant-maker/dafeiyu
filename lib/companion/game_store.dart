/// 作品（小游戏）的本地仓库：索引一份 JSON，每个作品的 HTML 单独一个文件。
///
/// 0.78.1 之前只写 `SharedPreferences`——那条 Pigeon 通道在主人手机上整条断掉
/// 的时候（0.74 设置、0.77 对话都栽在这上面），`list()` 直接抛，
/// 作品页就永远停在转圈上：内置的和自己做的**一个都打不开**。
/// 现在和设置、对话同一套：**文件是主，prefs 每次也写**，哪条成了都算存住。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/settings_file.dart';
import 'game.dart';

const String kGameIndexKey = 'moss.games.v1';

String gameHtmlKey(String id) => 'moss.game.html.$id';

/// 文件层的名字（都在同一个目录里，见 `lib/settings/settings_file_io.dart`）。
const String _indexFile = 'games/index.json';

String _htmlFile(String id) => 'games/$id.html';

/// 一次保存的结果。以前只返回 `Game?`，失败时他只知道「没存成」，
/// 分不清是 id 对不上、内容被拦、还是写盘出错——于是拿同一个坏 id 连试三次。
class GameSaveOutcome {
  const GameSaveOutcome({
    this.game,
    this.reason = '',
    this.created = false,
    this.recovered = false,
  });

  final Game? game;

  /// 失败原因，直接能给他看的一句话。
  final String reason;

  /// 这次是新开的，还是在改旧的。
  final bool created;

  /// id 对不上/不像 id，已经按标题或新建处理了。
  final bool recovered;

  bool get ok => game != null;
}

class GameStore {
  GameStore({SharedPreferences? prefs}) : _prefs = prefs;

  /// 注入缝：默认就是真实的文件层（和设置、对话同一套目录）。
  /// 测试里换成内存实现，才能在"prefs 全空"的情况下验证文件这条路。
  static Future<String?> Function(String name) reader = readNamedJson;
  static Future<SettingsWriteResult> Function(String name, String json) writer =
      writeNamedJson;

  SharedPreferences? _prefs;

  Future<SharedPreferences> _open() async => _prefs ??= await SharedPreferences.getInstance();

  /// 写盘（文件 + prefs 各写一份）。返回文件那层成没成，只用来决定提示语。
  ///
  /// 文件里存的是"JSON 包一层"（换行、引号都不丢），prefs 没法包就存原文——
  /// 所以 [prefsValue] 可以单独给，不传就用 [value]。
  Future<bool> _put(
    String name,
    String value, {
    String? prefsKey,
    String? prefsValue,
  }) async {
    bool fileOk = false;
    try {
      final SettingsWriteResult r = await GameStore.writer(name, value);
      fileOk = r.ok;
    } catch (e) {
      debugPrint('[moss] game file write failed ($name): $e');
    }
    if (prefsKey != null) {
      try {
        final SharedPreferences p = await _open();
        await p.setString(prefsKey, prefsValue ?? value);
      } catch (e) {
        debugPrint('[moss] game prefs write failed ($prefsKey): $e');
      }
    }
    return fileOk;
  }

  Future<void> _drop(String name, {String? prefsKey}) async {
    await _put(name, '[]', prefsKey: null);
    if (prefsKey == null) return;
    try {
      final SharedPreferences p = await _open();
      await p.remove(prefsKey);
    } catch (e) {
      debugPrint('[moss] game prefs remove failed ($prefsKey): $e');
    }
  }

  /// 索引行：文件优先，prefs 兜底；文件没有而 prefs 有时顺手搬过来。
  Future<List<Map<String, Object?>>> _metas() async {
    final String? fileRaw = await _raw(_indexFile);
    if (fileRaw != null) {
      final List<Map<String, Object?>> rows = gameMetaRows(fileRaw);
      if (rows.isNotEmpty) return rows;
    }
    String? prefsRaw;
    try {
      final SharedPreferences p = await _open();
      prefsRaw = p.getString(kGameIndexKey);
    } catch (e) {
      debugPrint('[moss] game index prefs unreadable: $e');
    }
    final List<Map<String, Object?>> rows = gameMetaRows(prefsRaw ?? '');
    if (rows.isNotEmpty) {
      // 老版本只存 prefs：这里顺手把索引和每件的正文都迁进文件，
      // 以后就不靠那条通道了（通道一断，作品会一件都列不出来）。
      await _put(_indexFile, jsonEncode(rows));
      for (final Map<String, Object?> row in rows) {
        final String id = '${row['id']}';
        if (id.isEmpty || await _raw(_htmlFile(id)) != null) continue;
        try {
          final SharedPreferences p = await _open();
          final String body = p.getString(gameHtmlKey(id)) ?? '';
          if (body.trim().isNotEmpty) await _putBody(id, body);
        } catch (e) {
          debugPrint('[moss] game body migrate failed ($id): $e');
        }
      }
    }
    return rows;
  }

  Future<String?> _raw(String name) async {
    try {
      final String? raw = await GameStore.reader(name);
      return raw != null && raw.trim().isNotEmpty ? raw : null;
    } catch (e) {
      debugPrint('[moss] game file read failed ($name): $e');
      return null;
    }
  }

  /// 新的排前面。
  ///
  /// 一条都读不出来也**不许抛**：作品页拿不到列表就当空列表显示，
  /// 让人至少能看见内置作品、看见"还没有"这句提示。
  Future<List<Game>> list() async {
    final List<Game> games = <Game>[];
    int lost = 0;
    List<Map<String, Object?>> metas;
    try {
      metas = await _metas();
    } catch (e) {
      debugPrint('[moss] games index unreadable: $e');
      metas = <Map<String, Object?>>[];
    }
    for (final Map<String, Object?> meta in metas) {
      final String id = '${meta['id']}';
      String html = '';
      try {
        html = await _body(id);
      } catch (e) {
        debugPrint('[moss] game body read failed ($id): $e');
      }
      if (html.trim().isEmpty) {
        // 索引里有、代码却丢了：留着占位，别让作品凭空消失。
        lost++;
      }
      final Game? game = Game.fromJson(
        meta,
        html.trim().isEmpty ? _kLostHtml : html,
      );
      if (game != null) games.add(game);
    }
    if (lost > 0) debugPrint('[moss] games with missing html: $lost');
    games.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return games;
  }

  /// 正文：文件 → prefs（老数据）。
  Future<String> _body(String id) async {
    final String? raw = await _raw(_htmlFile(id));
    if (raw != null) {
      // 文件里存的是 JSON 字符串（换行/引号都不丢）。
      try {
        final Object? decoded = jsonDecode(raw);
        if (decoded is String && decoded.trim().isNotEmpty) return decoded;
      } catch (_) {
        if (raw.trim().isNotEmpty) return raw;
      }
    }
    try {
      final SharedPreferences p = await _open();
      return p.getString(gameHtmlKey(id)) ?? '';
    } catch (e) {
      debugPrint('[moss] game prefs body unreadable ($id): $e');
      return '';
    }
  }

  Future<void> _putBody(String id, String body) async {
    await _put(
      _htmlFile(id),
      jsonEncode(body),
      prefsKey: gameHtmlKey(id),
      prefsValue: body,
    );
  }

  Future<void> _putIndex(List<Map<String, Object?>> metas) async {
    await _put(_indexFile, jsonEncode(metas), prefsKey: kGameIndexKey);
  }

  /// [id] 给了就是改那一份（版本迭代），不给就是新建。
  ///
  /// 主人玩过给反馈时，他要改的是同一份，而不是丢一个新的在旁边。
  ///
  /// 但模型不一定听话——它经常懒得带 id，于是「改一版」变成「列表里多一件」。
  /// 所以这里补一道：**没带 id 时，如果标题和已有某件一样，就当改那一件。**
  /// 主人看到的才是「改好了」，不是「怎么又来了一个」。
  Future<GameSaveOutcome> saveDetailed({
    required String title,
    required String html,
    String note = '',
    String? id,
  }) async {
    final String cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      return const GameSaveOutcome(reason: '标题是空的，没存。');
    }
    final String body = Game.wrap(html);
    if (body.trim().isEmpty) {
      return const GameSaveOutcome(reason: '代码是空的，没存。');
    }

    final List<Map<String, Object?>> metas = await _metas();

    String? keep = id?.trim();
    bool recovered = false;
    // 模型有时会自己编一个 id，或者把标题当成 id 传过来。
    if (keep != null && keep.isNotEmpty && !_looksLikeId(keep)) {
      debugPrint('[moss] game save: 不收这个 id（$keep），按标题认领');
      keep = null;
      recovered = true;
    }
    if (keep != null && keep.isNotEmpty) {
      final bool exists = metas.any((Map<String, Object?> row) => '${row['id']}' == keep);
      if (!exists) {
        // 以前这里直接失败——他就永远卡在这个不存在的 id 上。
        debugPrint('[moss] game save: id 不存在（$keep），改按标题认领');
        keep = null;
        recovered = true;
      }
    }
    if (keep == null) {
      final String wanted = _normalizeTitle(cleanTitle);
      for (final Map<String, Object?> row in metas) {
        if (_normalizeTitle('${row['title'] ?? ''}') == wanted) {
          keep = '${row['id']}';
          debugPrint('[moss] game save: id 缺失，按标题认领 ${row['id']}');
          break;
        }
      }
    }

    if (keep != null && keep.isNotEmpty) {
      for (final Map<String, Object?> row in metas) {
        if ('${row['id']}' != keep) continue;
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
        // 先写正文再写索引：索引指向一个已经存在的键，
        // 反过来的话中途失败就会留下「有目录没文件」的空作品。
        await _putBody(keep, body);
        await _putIndex(metas);
        if ((await _body(keep)).length != body.length) {
          return GameSaveOutcome(
            reason: '写进去了但读不回来（存储没落盘），这次先别告诉主人保存成功。',
            recovered: recovered,
          );
        }
        return GameSaveOutcome(game: revised, recovered: recovered);
      }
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
    await _putBody(fresh, body);
    await _putIndex(metas);
    if ((await _body(fresh)).length != body.length) {
      return GameSaveOutcome(
        reason: '写进去了但读不回来（存储没落盘），这次先别告诉主人保存成功。',
        recovered: recovered,
      );
    }
    return GameSaveOutcome(game: game, created: true, recovered: recovered);
  }

  /// 老接口：只关心成没成。
  Future<Game?> save({
    required String title,
    required String html,
    String note = '',
    String? id,
  }) async =>
      (await saveDetailed(title: title, html: html, note: note, id: id)).game;

  /// 清理历史上「改一版就多一件」留下的重复：同名只留最新的那一份。
  ///
  /// 之前没带 id 的改版全变成了新条目，列表里会堆成一片同名作品。
  /// 这里按标题分组，保留最新的（同时间就看版本号），其它连 HTML 一起删掉。
  /// 返回删掉的数量。
  Future<int> mergeSameTitle() async {
    final List<Map<String, Object?>> metas = await _metas();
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
    await _putIndex(kept);
    for (final String id in drop) {
      await _drop(_htmlFile(id), prefsKey: gameHtmlKey(id));
    }
    debugPrint('[moss] merged $removed duplicate work(s)');
    return removed;
  }

  Future<void> remove(String id) async {
    final List<Map<String, Object?>> metas = <Map<String, Object?>>[
      for (final Map<String, Object?> row in await _metas())
        if ('${row['id']}' != id) row,
    ];
    await _putIndex(metas);
    await _drop(_htmlFile(id), prefsKey: gameHtmlKey(id));
  }
}

/// 正文丢了时占位，点开能看到一句话而不是空白。
const String _kLostHtml = '<!doctype html><html lang="zh"><head><meta charset="utf-8">'
    '<meta name="viewport" content="width=device-width,initial-scale=1"></head>'
    '<body style="margin:0;background:#0b1114;color:#e8f1ee;font:15px/1.7 '
    '-apple-system,sans-serif;padding:24px">'
    '<p>这个作品的代码没存下来（只剩目录）。</p>'
    '<p>跟他说「重做一遍」，他会重新写一份。</p></body></html>';

/// id 是 App 生成的 `g<微秒>`，或者内置作品的 `builtin:xxx`。
bool _looksLikeId(String raw) =>
    raw.startsWith('builtin:') || RegExp(r'^g\d{6,}$').hasMatch(raw);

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
