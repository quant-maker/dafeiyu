import 'package:feiyu/companion/sanitize.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('洗掉正文里的假工具调用', () {
    test('完整的 <tool_call> 块被删干净', () {
      const raw = '我搜一下。\n<tool_call>\n{"name": "search_web", "arguments": {"query": "唐飞虎"}}\n</tool_call>';
      final out = stripToolCallText(raw);
      expect(out, '我搜一下。');
      expect(out, isNot(contains('tool_call')));
      expect(out, isNot(contains('search_web')));
    });

    test('流被截断、只有开头标签时，后面的全丢掉', () {
      const raw = '等我一下\n<tool_call>\n{"name": "fetch_url"';
      expect(stripToolCallText(raw), '等我一下');
    });

    test('只剩一个收尾标签时，什么也不剩', () {
      expect(stripToolCallText('</tool_call>'), isEmpty);
      expect(hasSpeakableText('</tool_call>'), isFalse);
    });

    test('```json 调用块也删掉', () {
      const raw = '好的！\n```json\n{"name": "search_web", "arguments": {"query": "kimi"}}\n```';
      final out = stripToolCallText(raw);
      expect(out, '好的！');
    });

    test('正常的话一个字都不动', () {
      const raw = '唐飞虎是 Kimi 的开发者关系负责人，网名叫「岛娘」。\n11 月底他宣布离职。';
      expect(stripToolCallText(raw), raw);
      expect(hasSpeakableText(raw), isTrue);
    });

    test('多出来的空行收一收', () {
      expect(stripToolCallText('嗯\n\n\n\n好'), '嗯\n\n好');
    });

    test('空串 / 纯空白', () {
      expect(stripToolCallText(''), isEmpty);
      expect(stripToolCallText('   \n '), isEmpty);
      expect(hasSpeakableText('  '), isFalse);
    });
  });
}
