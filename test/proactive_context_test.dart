import 'package:moss/companion/initiative.dart';
import 'package:moss/companion/proactive_context.dart';
import 'package:flutter_test/flutter_test.dart';

List<ConvoLine> _chat(int pairs) => <ConvoLine>[
      for (var i = 0; i < pairs; i++) ...<ConvoLine>[
        (role: 'user', content: '主人第$i句：在说同一件事'),
        (role: 'assistant', content: '我第$i句：接着这件事聊'),
      ],
    ];

void main() {
  group('主动开口用的是同一份上下文', () {
    test('角色按原样保留：他说过的仍然是 assistant', () {
      final convo = proactiveConvo(
        systemPrompt: '你是 Moss',
        history: _chat(3),
        nudge: '你在想要不要说话',
      );
      final roles = convo.map((m) => m['role']).toList();
      expect(roles.first, 'system');
      expect(roles.last, 'system');
      expect(roles.where((r) => r == 'assistant').length, 3);
      expect(roles.where((r) => r == 'user').length, 3);
      // 没有把「我：…」塞进 user 里
      final userText = convo.where((m) => m['role'] == 'user').map((m) => m['content']).join();
      expect(userText, isNot(contains('我：')));
    });

    test('nudge 放在最后，并标明不是他说的话', () {
      final convo = proactiveConvo(systemPrompt: 's', history: _chat(1), nudge: '心跳：要不要开口');
      final last = convo.last;
      expect(last['role'], 'system');
      expect(last['content'], contains('不是他发来的消息'));
      expect(last['content'], contains('要不要开口'));
      expect(convo.length, 4);
    });

    test('只留尾巴，免得上下文越滚越大', () {
      final convo = proactiveConvo(systemPrompt: 's', history: _chat(40), nudge: 'n', limit: 10);
      expect(convo.length, 1 + 10 + 1);
      expect(convo[1]['content'], contains('主人第35句'));
      expect(convo[convo.length - 2]['content'], contains('我第39句'));
    });

    test('空消息不占位置', () {
      final convo = proactiveConvo(
        systemPrompt: 's',
        history: <ConvoLine>[
          (role: 'user', content: '在吗'),
          (role: 'assistant', content: '   '),
          (role: 'user', content: '帮我看看'),
        ],
        nudge: 'n',
      );
      expect(convo.length, 4);
    });
  });

  group('心跳该不该插话', () {
    InitiativeMode decide(Duration quiet, {int unanswered = 0, bool material = true, bool share = true}) =>
        heartbeatDecision(
          quietFor: quiet,
          unanswered: unanswered,
          hasMaterial: material,
          shareAllowed: share,
        );

    test('刚聊完两分钟：闭嘴，别把话题岔开', () {
      expect(decide(const Duration(minutes: 2)), InitiativeMode.silent);
      expect(decide(const Duration(minutes: 5)), InitiativeMode.silent);
    });

    test('安静下来、手上有东西：可以分享', () {
      expect(decide(const Duration(minutes: 20)), InitiativeMode.share);
    });

    test('安静下来但没新东西：只是想说句话', () {
      expect(decide(const Duration(minutes: 20), material: false), InitiativeMode.chat);
    });

    test('连着两句没人接：收着', () {
      expect(decide(const Duration(minutes: 40), unanswered: 2), InitiativeMode.silent);
    });

    test('关掉分享：就算有材料也只闲聊', () {
      expect(decide(const Duration(minutes: 40), share: false), InitiativeMode.chat);
    });
  });

  group('他会怎么形容现在这个空档', () {
    test('热聊时不许说「你有空档」', () {
      final line = heartbeatSituation(const Duration(minutes: 2));
      expect(line, contains('不是空档'));
    });

    test('话头还热', () {
      expect(heartbeatSituation(const Duration(minutes: 8)), contains('话头还在'));
    });

    test('真散了', () {
      expect(heartbeatSituation(const Duration(hours: 5)), contains('话题早就过去了'));
    });
  });
}
