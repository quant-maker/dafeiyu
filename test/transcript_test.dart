import 'package:moss/companion/transcript.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 30, 15, 7);

  group('多选复制成一段文本', () {
    test('每条带时间和说话人，按给的顺序', () {
      final text = formatTranscript(<TranscriptLine>[
        (role: 'user', content: '他搜索又失败了', at: DateTime(2026, 11, 30, 15, 5)),
        (role: 'assistant', content: '必应这次连不上', at: DateTime(2026, 11, 30, 15, 6)),
      ], now: now);
      expect(text, '[15:05] 主人：他搜索又失败了\n\n[15:06] Moss：必应这次连不上');
    });

    test('空消息不留空行', () {
      final text = formatTranscript(<TranscriptLine>[
        (role: 'user', content: '在吗', at: now),
        (role: 'assistant', content: '   ', at: now),
        (role: 'assistant', content: '在', at: now),
      ], now: now);
      expect(text.split('\n\n').length, 2);
      expect(text, contains('在吗'));
      expect(text.trimRight().endsWith('Moss：在'), isTrue);
    });

    test('不是今天的消息带月日', () {
      final text = formatTranscript(<TranscriptLine>[
        (role: 'user', content: '昨天的', at: DateTime(2026, 11, 29, 22, 3)),
      ], now: now);
      expect(text, '[11-29 22:03] 主人：昨天的');
    });

    test('未知角色原样写，不假装是主人', () {
      final text = formatTranscript(<TranscriptLine>[
        (role: 'system', content: '提示', at: now),
      ], now: now);
      expect(text, contains('system：提示'));
    });

    test('全空就返回空串（不会复制一堆空行）', () {
      expect(formatTranscript(const <TranscriptLine>[], now: now), '');
      expect(
        formatTranscript(<TranscriptLine>[(role: 'user', content: ' ', at: now)], now: now),
        '',
      );
    });

    test('长对话能原样带出去（不截断）', () {
      final long = '很长的一段话。' * 200;
      final text = formatTranscript(
        <TranscriptLine>[(role: 'assistant', content: long, at: now)],
        now: now,
      );
      expect(text.contains(long), isTrue);
    });
  });

  group('说话人称呼', () {
    test('主人 / Moss', () {
      expect(speakerOf('user'), '主人');
      expect(speakerOf('assistant'), 'Moss');
      expect(speakerOf('tool'), 'tool');
    });
  });
}
