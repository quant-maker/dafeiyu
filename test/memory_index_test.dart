import 'package:feiyu/companion/memory_index.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime _daysAgo(int d, {int hour = 20}) {
  final n = DateTime(2026, 12, 3, hour);
  return n.subtract(Duration(days: d));
}

void main() {
  test('日子说法：今天 / 昨天 / 前天 / N 天前 / 更早写月日', () {
    final now = DateTime(2026, 12, 3, 18);
    expect(dayLabel(DateTime(2026, 12, 3, 9), now: now), '今天');
    expect(dayLabel(DateTime(2026, 12, 2, 23), now: now), '昨天');
    expect(dayLabel(DateTime(2026, 12, 1, 12), now: now), '前天');
    expect(dayLabel(DateTime(2026, 11, 29, 12), now: now), '4 天前');
    expect(dayLabel(DateTime(2026, 11, 20, 12), now: now), '11 月 20 日');
  });

  test('前几天的事按「越上面越近」排，同一天只写一次日期', () {
    final text = datedMemory(<MemoryItem>[
      (at: _daysAgo(2), text: '他说周五不加班'),
      (at: _daysAgo(1), text: '聊到那只叫豆豆的猫'),
      (at: _daysAgo(1, hour: 10), text: '他早上没吃早饭'),
    ], now: DateTime(2026, 12, 3, 18));

    expect(text, startsWith('前几天的事'));
    final yesterday = text.indexOf('昨天');
    final before = text.indexOf('前天');
    expect(yesterday, lessThan(before), reason: '昨天要排在前天前面');
    // 同一天的第二条不再重复「昨天：」
    expect('昨天'.allMatches(text).length, 1);
    expect(text, contains('- 他早上没吃早饭'));
  });

  test('超过字数上限就截断，不硬塞', () {
    final items = <MemoryItem>[
      for (var i = 0; i < 40; i++) (at: _daysAgo(i % 5 + 1), text: '第 $i 条挺长的一段回忆，用来把上下文顶爆'),
    ];
    final text = datedMemory(items, maxChars: 300, now: DateTime(2026, 12, 3, 18));
    expect(text.length, lessThanOrEqualTo(320));
    expect(text, isNot(contains('第 39 条')));
  });

  test('空输入就是空字符串，别在 prompt 里留个空标题', () {
    expect(datedMemory(const <MemoryItem>[], now: DateTime(2026, 12, 3)), '');
    expect(datedMemory(<MemoryItem>[(at: DateTime(2026, 12, 1), text: '   ')]), '');
  });
}
