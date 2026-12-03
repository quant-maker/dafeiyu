import 'package:feiyu/companion/writing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('写作方向讲的是「具体」，不是「简短」', () {
    expect(kWritingRules, contains('具体'));
    expect(kWritingRules, contains('总结词'));
    // 别又把「短」当唯一标准
    expect(kWritingRules, isNot(contains('一两句')));
  });

  test('收藏瞬间：要一件事 + 一个反应，字数放宽到 110', () {
    final p = footprintPrompt();
    expect(p, contains('110'));
    expect(p, isNot(contains('60 字')));
    expect(p, contains('NONE'));
    expect(p, contains('反应'));
  });

  test('空话识别：总结词堆着、又没有具体东西的算空', () {
    expect(looksEmptyWriting('今天挺充实，心情复杂'), isTrue);
    expect(looksEmptyWriting('感觉不错，收获很多'), isTrue);
  });

  test('有具体的东西就不是空话', () {
    expect(looksEmptyWriting('他问「你吃了吗」，我说吃了，其实没吃'), isFalse);
    expect(looksEmptyWriting('今天挺充实，但他连着问了三次同一句话'), isFalse);
    expect(looksEmptyWriting('挺开心的，3 点那次他笑出声'), isFalse);
  });

  test('空白算什么都没写', () {
    expect(looksEmptyWriting(''), isTrue);
    expect(looksEmptyWriting('   '), isTrue);
  });
}
