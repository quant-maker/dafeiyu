import 'package:feiyu/companion/game_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<GameStore> _store() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return GameStore(prefs: await SharedPreferences.getInstance());
}

const String _html = '<!doctype html><html><body><canvas></canvas></body></html>';

void main() {
  test('新建后能列出来', () async {
    final GameStore store = await _store();
    final GameSaveOutcome out =
        await store.saveDetailed(title: '打砖块', html: _html);
    expect(out.ok, isTrue);
    expect(out.created, isTrue);
    final List<dynamic> games = await store.list();
    expect(games.length, 1);
    expect(games.first.title, '打砖块');
  });

  test('id 不存在时按标题认领，不再直接失败', () async {
    final GameStore store = await _store();
    final GameSaveOutcome first =
        await store.saveDetailed(title: '打砖块', html: _html);
    final String id = first.game!.id;

    // 模型给了一个不存在的 id：以前这里返回 null，她就永远卡住。
    final GameSaveOutcome again = await store.saveDetailed(
      title: '打砖块',
      html: '$_html<!--v2-->',
      id: 'g999999999999999',
    );
    expect(again.ok, isTrue);
    expect(again.recovered, isTrue);
    expect(again.game!.id, id);
    expect(again.game!.revision, 2);
    expect((await store.list()).length, 1);
  });

  test('标题当 id 传过来也不上当', () async {
    final GameStore store = await _store();
    await store.saveDetailed(title: '打砖块', html: _html);
    final GameSaveOutcome out = await store.saveDetailed(
      title: '打砖块',
      html: '$_html<!--v2-->',
      id: '打砖块',
    );
    expect(out.ok, isTrue);
    expect(out.recovered, isTrue);
    expect((await store.list()).length, 1);
  });

  test('同名第二次算改版，不加新条目', () async {
    final GameStore store = await _store();
    await store.saveDetailed(title: '贪吃蛇', html: _html);
    final GameSaveOutcome out =
        await store.saveDetailed(title: ' 贪吃蛇 ', html: '$_html<!--v2-->');
    expect(out.game!.revision, 2);
    expect((await store.list()).length, 1);
  });

  test('正文丢了也留在列表里，不会凭空消失', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final GameStore store = GameStore(prefs: prefs);
    final GameSaveOutcome out =
        await store.saveDetailed(title: '半成品', html: _html);
    await prefs.remove(gameHtmlKey(out.game!.id));

    final List<dynamic> games = await store.list();
    expect(games.length, 1);
    expect('${games.first.html}', contains('没存下来'));
  });

  test('空标题不写入', () async {
    final GameStore store = await _store();
    final GameSaveOutcome out = await store.saveDetailed(title: '  ', html: _html);
    expect(out.ok, isFalse);
    expect(out.reason, contains('标题'));
    expect(await store.list(), isEmpty);
  });
}
