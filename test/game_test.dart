import 'package:feiyu/companion/game.dart';
import 'package:feiyu/companion/game_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('她只写了一段 canvas + script 也补成完整的一页', () {
    final html = Game.wrap('<canvas id="c"></canvas><script>1</script>');
    expect(html, contains('<!doctype html>'));
    expect(html, contains('name="viewport"'));
    expect(html, contains('canvas id="c"'));
  });

  test('已有 viewport 的不重复加', () {
    const src = '<html><head><meta name="viewport" content="width=device-width"></head>'
        '<body>ok</body></html>';
    final html = Game.wrap(src);
    expect('name="viewport"'.allMatches(html).length, 1);
  });

  test('有 html 没 head 的，往 body 前补 head', () {
    final html = Game.wrap('<html><body><p>x</p></body></html>');
    expect(html, contains('<head><meta name="viewport"'));
    expect(html.indexOf('viewport'), lessThan(html.indexOf('<body>')));
  });

  test('background 默认给深色，暗色主题下不至于黑底黑字', () {
    expect(Game.defaultStyle, contains('background:#0b1114'));
    expect(Game.defaultStyle, contains('color:#e8f1ee'));
  });

  test('从模型输出里抠 HTML：带围栏 / 带解释都能取', () {
    expect(extractHtml('```html\n<p>hi</p>\n```'), '<p>hi</p>');
    expect(extractHtml('给你做好了：\n```\n<b>x</b>\n```\n玩得开心'), '<b>x</b>');
    expect(extractHtml('说明在前 <div>a</div> 说明在后'), '<div>a</div>');
  });

  test('索引坏了不崩，只是没有作品', () {
    expect(gameMetaRows(''), isEmpty);
    expect(gameMetaRows('{"a":1}'), isEmpty);
    expect(gameMetaRows('nope'), isEmpty);
    expect(gameMetaRows('[{"id":"g1","title":"接鱼","createdAt":1}]'), hasLength(1));
  });

  test('作品 JSON 往返：标题、说明、时间都在', () {
    final game = Game(
      id: 'g1',
      title: '接住小鱼',
      html: '<p>x</p>',
      note: '点屏幕移动',
      createdAt: DateTime(2026, 12, 3, 10),
    );
    final back = Game.fromJson(game.toJson(), game.html)!;
    expect(back.title, '接住小鱼');
    expect(back.note, '点屏幕移动');
    expect(back.createdAt, DateTime(2026, 12, 3, 10));
    expect(back.html, '<p>x</p>');
  });
}
