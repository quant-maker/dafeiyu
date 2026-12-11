import 'package:flutter_test/flutter_test.dart';
import 'package:moss/companion/game_store.dart';
import 'package:moss/settings/settings_file.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 主人 12-11：「手机上他的作品一个都打不开，内置的也打不开」。
///
/// 根因：GameStore 只写 SharedPreferences。那条通道在他手机上整条断掉的时候
/// `list()` 直接抛，作品页永远转圈——连内置作品都列不出来。
/// 现在文件为主、prefs 每次也写；这一组盯"prefs 空着也能读到文件里的作品"。
void main() {
  late Map<String, String> disk;

  setUp(() {
    disk = <String, String>{};
    GameStore.reader = (String name) async => disk[name];
    GameStore.writer = (String name, String json) async {
      disk[name] = json;
      return const SettingsWriteResult(SettingsStore.data, 'memory');
    };
  });

  tearDown(() {
    GameStore.reader = readNamedJson;
    GameStore.writer = writeNamedJson;
  });

  const html = '<!doctype html><html><body><canvas id="c"></canvas></body></html>';

  test('prefs 全空也能从文件读到作品（文件是主）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final GameStore store = GameStore(prefs: await SharedPreferences.getInstance());
    final GameSaveOutcome out = await store.saveDetailed(title: '接鱼', html: html);
    expect(out.ok, isTrue);
    // 正文和索引都落到了"文件"里
    expect(disk.keys.where((k) => k.startsWith('games/')).length, 2);

    // 换一个读不到任何 prefs 的实例：模拟 prefs 通道死掉
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final GameStore fresh = GameStore(prefs: await SharedPreferences.getInstance());
    final List<dynamic> games = await fresh.list();
    expect(games.length, 1);
    expect(games.first.title, '接鱼');
    expect(games.first.html, contains('canvas'));
  });

  test('改版写回文件，重开还是同一件（版本 +1）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final GameStore store = GameStore(prefs: await SharedPreferences.getInstance());
    final String id = (await store.saveDetailed(title: '接鱼', html: html)).game!.id;
    final GameSaveOutcome second = await store.saveDetailed(
      title: '接鱼',
      html: '<!doctype html><html><body><p>v2</p></body></html>',
      id: id,
    );
    expect(second.ok, isTrue);
    expect(second.game!.revision, 2);

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final GameStore fresh = GameStore(prefs: await SharedPreferences.getInstance());
    final List<dynamic> games = await fresh.list();
    expect(games.length, 1);
    expect(games.first.revision, 2);
    expect(games.first.html, contains('v2'));
  });

  test('删掉之后文件里也不再列出', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final GameStore store = GameStore(prefs: await SharedPreferences.getInstance());
    final String id = (await store.saveDetailed(title: '接鱼', html: html)).game!.id;
    await store.remove(id);
    expect(await store.list(), isEmpty);
  });

  test('索引坏了也只当空列表，不抛（页面才不会永远转圈）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kGameIndexKey: '这不是 JSON',
    });
    final GameStore store = GameStore(prefs: await SharedPreferences.getInstance());
    final List<dynamic> games = await store.list();
    expect(games, isEmpty);
  });

  test('老版本只存在 prefs 里的作品，第一次列出来就迁进文件', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      kGameIndexKey:
          '[{"id":"g123456789","title":"老作品","createdAt":1700000000000,"revision":1}]',
      gameHtmlKey('g123456789'): html,
    });
    final GameStore store = GameStore(prefs: await SharedPreferences.getInstance());
    final List<dynamic> games = await store.list();
    expect(games.length, 1);
    expect(games.first.title, '老作品');
    expect(disk.containsKey('games/index.json'), isTrue);
    expect(disk.containsKey('games/g123456789.html'), isTrue);
  });
}
