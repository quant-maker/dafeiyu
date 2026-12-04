import 'package:feiyu/companion/game_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _html = '<html><body><canvas></canvas><script>'
    'addEventListener("pointerdown",()=>{});function l(){requestAnimationFrame(l)}l();'
    '</script></body></html>';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('同名重复件合并成一份，留最新的', () async {
    final store = GameStore();
    // 直接写索引，模拟旧版本留下的三条同名记录
    final prefs = await SharedPreferences.getInstance();
    final old = <Map<String, Object?>>[
      <String, Object?>{'id': 'g1', 'title': '接鱼', 'note': '', 'createdAt': 1000, 'revision': 1},
      <String, Object?>{'id': 'g2', 'title': '接鱼', 'note': '', 'createdAt': 2000, 'revision': 1},
      <String, Object?>{'id': 'g3', 'title': '接鱼 ', 'note': '', 'createdAt': 3000, 'revision': 1},
    ];
    await prefs.setString(
        kGameIndexKey, '[${old.map((e) => '{"id":"${e['id']}","title":"${e['title']}","note":"","createdAt":${e['createdAt']},"revision":1}').join(',')}]');
    for (final id in <String>['g1', 'g2', 'g3']) {
      await prefs.setString(gameHtmlKey(id), _html);
    }

    final removed = await store.mergeSameTitle();
    expect(removed, 2);
    final list = await store.list();
    expect(list, hasLength(1));
    expect(list.single.id, 'g3', reason: '留最新的那条');
    // 被删掉的 HTML 也要清掉，别在本地留垃圾
    expect(prefs.getString(gameHtmlKey('g1')), isNull);
    expect(prefs.getString(gameHtmlKey('g2')), isNull);
  });

  test('不同标题不会被合并', () async {
    final store = GameStore();
    await store.save(title: '接鱼', html: _html);
    await store.save(title: '打地鼠', html: _html);
    expect(await store.mergeSameTitle(), 0);
    expect(await store.list(), hasLength(2));
  });

  test('只剩一份时什么都不做', () async {
    final store = GameStore();
    await store.save(title: '接鱼', html: _html);
    expect(await store.mergeSameTitle(), 0);
  });
}
