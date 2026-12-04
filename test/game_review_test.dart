import 'dart:convert';

import 'package:feiyu/companion/game.dart';
import 'package:feiyu/companion/game_review.dart';
import 'package:feiyu/companion/game_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 一份「合格」的极简游戏：有触摸、有帧循环、没有外链。
const String kGoodGame = '''
<!doctype html><html><head><meta name="viewport" content="width=device-width">
<style>body{margin:0;background:#0b1114;color:#e8f1ee}canvas{display:block}</style></head>
<body><canvas id="c"></canvas><div id="score">分数 0</div><button id="again">重开</button>
<script>
const c=document.getElementById('c'),x=c.getContext('2d');
function fit(){c.width=innerWidth;c.height=innerHeight}addEventListener('resize',fit);fit();
let s=0;
addEventListener('pointerdown',()=>{s++;document.getElementById('score').textContent='分数 '+s});
function loop(){x.fillStyle='#0b1114';x.fillRect(0,0,c.width,c.height);requestAnimationFrame(loop)}loop();
</script></body></html>
''';

void main() {
  test('合格的能过（外观建议不算不合格）', () {
    expect(passesReview(kGoodGame), isTrue);
    expect(reviewGame(kGoodGame).where((i) => i.fatal), isEmpty);
  });

  test('丑是有痕迹的：默认字体、纯色平涂、超小字号都会被点出来', () {
    final plain = '<html><head><style>body{background:#000;color:#fff}</style></head>'
        '<body><canvas></canvas><script>'
        'addEventListener("pointerdown",()=>{});'
        'function l(){requestAnimationFrame(l)}l();</script></body></html>';
    final issues = reviewGame(plain);
    final joined = issues.map((i) => i.message).join('|');
    expect(joined, contains('font-family'));
    expect(joined, contains('平涂'));
    expect(issues.every((i) => !i.fatal), isTrue, reason: '只是建议，不该拦住能玩的游戏');
  });

  test('抄了起稿样式的就没什么可挑', () {
    const styled = '<html><head><style>'
        'body{background:radial-gradient(#16222a,#0b1114);color:#e8f1ee;'
        'font:15px/1.5 system-ui,sans-serif}'
        '.card{border-radius:14px;box-shadow:0 12px 30px rgba(0,0,0,.35)}'
        '</style></head><body><canvas></canvas><div class="card">分数 0</div><button>重开</button>'
        '<script>addEventListener("pointerdown",()=>{});'
        'function l(){requestAnimationFrame(l)}l();</script></body></html>';
    final issues = reviewGame(styled);
    expect(issues.map((i) => i.message).join('|'), isNot(contains('font-family')));
    expect(issues.map((i) => i.message).join('|'), isNot(contains('平涂')));
  });

  test('外链资源直接打回（离线就废）', () {
    final issues = reviewGame('$kGoodGame<img src="https://example.com/a.png">');
    expect(issues.any((i) => i.message.contains('外部资源')), isTrue);
    expect(issues.first.fatal, isTrue);
  });

  test('没有输入事件、没有帧循环、写死画布，都要打回', () {
    const bare = '<html><body><canvas width="960" height="540">'
        '<script>document.body.style.background="red"</script></body></html>';
    final issues = reviewGame(bare);
    final joined = issues.map((i) => i.message).join('|');
    expect(joined, contains('输入事件'));
    expect(joined, contains('requestAnimationFrame'));
    expect(joined, contains('写死了'));
    expect(passesReview(bare), isFalse);
  });

  test('alert 当界面要打回', () {
    final issues = reviewGame('$kGoodGame<script>alert("you win")</script>');
    expect(issues.any((i) => i.message.contains('alert')), isTrue);
  });

  test('没有分数/重开只是建议，不算致命', () {
    const noScore = '<html><head><meta name="viewport" content="width=device-width"></head>'
        '<body><canvas></canvas><script>'
        'addEventListener("pointerdown",()=>{});'
        'function l(){requestAnimationFrame(l)}l();</script></body></html>';
    final issues = reviewGame(noScore);
    expect(passesReview(noScore), isTrue);
    expect(issues.every((i) => !i.fatal), isTrue);
  });

  test('退回的话里带着要改什么，并提醒用同一个 id', () {
    final text = reviewMessage(reviewGame('<html><body>hi</body></html>'));
    expect(text, contains('不过关'));
    expect(text, contains('id'));
  });

  group('作品改版', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('带 id 改的是同一份，不会在旁边多出一个', () async {
      final store = GameStore();
      final first = (await store.save(title: '接鱼', html: kGoodGame))!;
      final revised = (await store.save(
        title: '接鱼',
        html: '$kGoodGame<!-- v2 -->',
        id: first.id,
      ))!;
      expect(revised.id, first.id);
      final list = await store.list();
      expect(list, hasLength(1));
      expect(list.single.html, contains('v2'));
    });

    test('id 对不上不失败、不新建：按标题认领（她会卡在坏 id 上连试三次）', () async {
      final store = GameStore();
      final saved = await store.save(title: '接鱼', html: kGoodGame);
      // 拿一个不存在的 id 改版：旧行为是直接失败，她因此连存三次都不成。
      final again = await store.save(title: '接鱼', html: kGoodGame, id: 'nope');
      expect(again, isNotNull);
      expect(again!.id, saved!.id);
      expect(again.revision, 2);
      expect(await store.list(), hasLength(1));
    });

    test('索引坏了不影响列表读出来', () async {
      final store = GameStore();
      final game = (await store.save(title: '接鱼', html: kGoodGame))!;
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kGameIndexKey)!;
      // 混进一行坏数据
      await prefs.setString(kGameIndexKey, raw.replaceFirst('[', '[{"oops":1},'));
      final list = await store.list();
      expect(list.any((g) => g.id == game.id), isTrue);
    });
  });

  test('Game.wrap 补的东西不破坏已合格的页面', () {
    final wrapped = Game.wrap(kGoodGame);
    expect(wrapped, contains('name="viewport"'));
    expect(jsonEncode(wrapped).isNotEmpty, isTrue);
  });
}
