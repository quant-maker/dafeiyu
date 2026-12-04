import 'package:feiyu/companion/game.dart';
import 'package:feiyu/companion/game_index.dart';
import 'package:flutter_test/flutter_test.dart';

Game _game(String id, String title, {String note = '', int day = 1}) => Game(
      id: id,
      title: title,
      html: '<p>x</p>',
      note: note,
      createdAt: DateTime(2026, 12, day),
    );

void main() {
  test('没有作品就不占提示的位置', () {
    expect(worksPromptLine(const <Game>[]), '');
  });

  test('每件一行，id 必须露出来（她拿它去改版）', () {
    final line = worksPromptLine(<Game>[
      _game('g2', '接住小鱼', note: '手指左右拖', day: 3),
      _game('g1', '打地鼠', day: 2),
    ]);
    expect(line, contains('接住小鱼（id=g2）：手指左右拖'));
    expect(line, contains('打地鼠（id=g1）'));
    // 新的在前
    expect(line.indexOf('接住小鱼'), lessThan(line.indexOf('打地鼠')));
    expect(line, contains('read_game'));
    expect(line, contains('别新建'));
  });

  test('件数有上限，免得提示越滚越长', () {
    final many = <Game>[for (var i = 0; i < 12; i++) _game('g$i', '作品$i', day: 1 + i)];
    final line = worksPromptLine(many, limit: 3);
    expect('（id='.allMatches(line).length, 3);
  });

  test('长代码截断时保留头和尾（结构在开头，循环/收尾在结尾）', () {
    final head = 'HEAD${'a' * 20000}';
    final tail = '${'b' * 8000}TAIL';
    final clipped = clipGameHtml(head + tail);
    expect(clipped.length, lessThanOrEqualTo(kMaxGameReadChars + 200));
    expect(clipped, startsWith('HEAD'));
    expect(clipped, contains('中间省略'));
    expect(clipped, endsWith('TAIL'));
  });

  test('短代码原样返回', () {
    expect(clipGameHtml('<p>hi</p>'), '<p>hi</p>');
  });
}
