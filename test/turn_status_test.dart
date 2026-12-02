import 'package:feiyu/companion/turn_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('状态行：她在干嘛、多久了、要不要停', () {
    test('前三秒不报秒数——报了让人慌', () {
      final st = turnStatus(phase: TurnPhase.thinking, elapsed: const Duration(seconds: 2));
      expect(st.text, '正在想…');
      expect(st.stuck, isFalse);
    });

    test('三秒后带上秒数', () {
      final st = turnStatus(phase: TurnPhase.searching, elapsed: const Duration(seconds: 8), detail: '短剧');
      expect(st.text, '正在搜「短剧」…（8 秒）');
      expect(st.stuck, isFalse);
    });

    test('二十五秒说还在跑', () {
      final st = turnStatus(phase: TurnPhase.computer, elapsed: const Duration(seconds: 30), detail: '跑测试');
      expect(st.text, '正在让电脑：跑测试…（30 秒，还在跑）');
      expect(st.stuck, isFalse);
    });

    test('一分钟以后明说可以停——别让人干等', () {
      final st = turnStatus(phase: TurnPhase.thinking, elapsed: const Duration(seconds: 73));
      expect(st.text, contains('73 秒'));
      expect(st.text, contains('可以停'));
      expect(st.stuck, isTrue);
    });

    test('读网页不把 URL 摆出来', () {
      final st = turnStatus(
        phase: TurnPhase.reading,
        elapsed: const Duration(seconds: 4),
        detail: 'https://example.com/a',
      );
      expect(st.text, contains('正在读网页'));
      expect(st.text, isNot(contains('example.com')));
    });
  });

  group('旧格式的 activity 也能认', () {
    test('「正在搜：短剧…」拆成搜索阶段 + 关键词', () {
      final parsed = parseActivity('正在搜：短剧…');
      expect(parsed.phase, TurnPhase.searching);
      expect(parsed.detail, '短剧');
    });

    test('「电脑上：跑测试…」拆成电脑阶段', () {
      final parsed = parseActivity('电脑上：跑测试…');
      expect(parsed.phase, TurnPhase.computer);
      expect(parsed.detail, '跑测试');
    });

    test('看图算在想，别的都兜底成想', () {
      expect(parseActivity('正在看图（gpt-4o）…').detail, '看图');
      expect(parseActivity('正在翻旧账…').phase, TurnPhase.reading);
      expect(parseActivity('').phase, TurnPhase.thinking);
      expect(parseActivity('等 45s 再换个说法搜…').detail, contains('45s'));
    });

    test('整句塞进状态行不会变成「正在想「正在搜…」」', () {
      final parsed = parseActivity('正在搜：短剧');
      final st = turnStatus(
        phase: parsed.phase,
        elapsed: const Duration(seconds: 5),
        detail: parsed.detail,
      );
      expect(st.text, '正在搜「短剧」…（5 秒）');
      expect(st.text, isNot(contains('正在想')));
    });
  });

  test('工具名对人话：别露出 web_fetch 这种词', () {
    expect(phaseForTool('search_web'), TurnPhase.searching);
    expect(phaseForTool('fetch_url'), TurnPhase.reading);
    expect(phaseForTool('dsh_task'), TurnPhase.computer);
    expect(phaseForTool('remember'), TurnPhase.thinking);
  });
}
