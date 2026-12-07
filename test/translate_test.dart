import 'package:feiyu/companion/translate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('目标语言表：空值＝关，常用语种都在', () {
    expect(kTranslateTargets.containsKey(''), isTrue);
    expect(translateEnabled(''), isFalse);
    expect(translateEnabled('  '), isFalse);
    expect(translateEnabled('en'), isTrue);
    expect(translateTargetName('en'), '英语');
    expect(translateTargetName('xx'), 'xx');
  });

  test('prompt 里带上目标语言和「只输出译文」的硬约束', () {
    final String p = translateSystemPrompt('ja');
    expect(p, contains('日语'));
    expect(p, contains('只输出译文'));
    expect(p, contains('（没听清）'));
    // 听不清不要编：这条是给对面用的，编一句假话比承认没听清更糟
    expect(p, contains('没法翻'));
  });

  test('清洗：去前缀、去成对引号、折叠空行', () {
    expect(cleanTranslation('译文：Hello there'), 'Hello there');
    expect(cleanTranslation('Translation: 你好'), '你好');
    expect(cleanTranslation('“你好”'), '你好');
    expect(cleanTranslation('「こんにちは」'), 'こんにちは');
    expect(cleanTranslation('  你好  \n\n\n\n  世界 '), '你好  \n\n  世界');
    expect(cleanTranslation(''), '');
    // 单边引号不属于成对，别乱切
    expect(cleanTranslation('“你好'), '“你好');
  });

  test('该不该念：空的或「没听清」不念', () {
    expect(shouldSpeakTranslation(''), isFalse);
    expect(shouldSpeakTranslation('（没听清）'), isFalse);
    expect(shouldSpeakTranslation('Hello'), isTrue);
  });
}
