import 'package:feiyu/companion/game.dart';
import 'package:feiyu/companion/game_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _v1 = '<html><body><canvas></canvas><script>'
    'addEventListener("pointerdown",()=>{});function l(){requestAnimationFrame(l)}l();'
    '</script></body></html>';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('改了标题还是同一件：版本号 +1，列表里只有一份', () async {
    final store = GameStore();
    final first = (await store.save(title: '接鱼', html: _v1))!;
    expect(first.revision, 1);

    // 她忘了带 id，只交回同名的新代码——这是最常见的那种「又生成一个新的」
    final second = (await store.save(title: '接鱼', html: '$_v1<!-- v2 -->'))!;

    expect(second.id, first.id, reason: '按标题认领，不该新建');
    expect(second.revision, 2);
    final list = await store.list();
    expect(list, hasLength(1));
    expect(list.single.html, contains('v2'));
    expect(list.single.revision, 2);
  });

  test('标题前后多空格、大小写不同，也算同一件', () async {
    final store = GameStore();
    final a = (await store.save(title: 'Catch Fish', html: _v1))!;
    final b = (await store.save(title: ' catch fish ', html: '$_v1<!-- x -->'))!;
    expect(b.id, a.id);
    expect(await store.list(), hasLength(1));
  });

  test('换了标题才算新作品（这是主人真想要两件的时候）', () async {
    final store = GameStore();
    await store.save(title: '接鱼', html: _v1);
    final other = (await store.save(title: '打地鼠', html: _v1))!;
    expect(other.revision, 1);
    expect(await store.list(), hasLength(2));
  });

  test('带 id 改版仍然优先，哪怕标题换了（她在改名）', () async {
    final store = GameStore();
    final a = (await store.save(title: '接鱼', html: _v1))!;
    final renamed = (await store.save(title: '接鱼 2', html: '$_v1<!-- y -->', id: a.id))!;
    expect(renamed.id, a.id);
    expect(renamed.revision, 2);
    final list = await store.list();
    expect(list, hasLength(1));
    expect(list.single.title, '接鱼 2');
  });

  test('版本号能存回索引，重启后还在', () async {
    final store = GameStore();
    final a = (await store.save(title: '接鱼', html: _v1))!;
    await store.save(title: '接鱼', html: '$_v1<!-- z -->');
    final again = await GameStore().list();
    expect(again.single.id, a.id);
    expect(again.single.revision, 2);
    final raw = again.single.toJson();
    expect(raw['revision'], 2);
  });

  test('老数据没有 revision 字段时按第 1 版读', () {
    final game = Game.fromJson(<String, Object?>{
      'id': 'g1',
      'title': '旧作品',
      'createdAt': DateTime(2026, 1, 1).millisecondsSinceEpoch,
    }, '<p>x</p>');
    expect(game, isNotNull);
    expect(game!.revision, 1);
  });
}
