import 'package:feiyu/companion/game_marker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('卡片消息能拼能解', () {
    final msg = gameMessage('g123', '接住小鱼');
    final parsed = parseGameMessage(msg)!;
    expect(parsed.id, 'g123');
    expect(parsed.title, '接住小鱼');
  });

  test('普通消息不会被误判成卡片', () {
    expect(parseGameMessage('做好了，在设置里'), isNull);
    expect(parseGameMessage(''), isNull);
    expect(parseGameMessage('[[game:]]没 id'), isNull);
    expect(parseGameMessage('[[game:g1'), isNull);
  });

  test('标题里带符号也不影响解析', () {
    final parsed = parseGameMessage(gameMessage('g9', '接鱼 · 第二版'))!;
    expect(parsed.id, 'g9');
    expect(parsed.title, '接鱼 · 第二版');
  });
}
