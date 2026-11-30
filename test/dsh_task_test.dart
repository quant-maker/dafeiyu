import 'dart:convert';

import 'package:feiyu/dsh/toolbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

List<DshEvent> _events() => <DshEvent>[
      const DshEvent(seq: 1, kind: DshEventKind.task, text: '跑一遍测试'),
      const DshEvent(seq: 2, kind: DshEventKind.booting, text: '正在唤醒电脑上的 DSH…'),
      const DshEvent(seq: 3, kind: DshEventKind.tool, title: 'pwsh', status: 'in_progress'),
      const DshEvent(seq: 4, kind: DshEventKind.toolDone, text: 'All tests passed!'),
      const DshEvent(seq: 5, kind: DshEventKind.tool, title: 'read', status: 'in_progress'),
      const DshEvent(seq: 6, kind: DshEventKind.text, text: '测试全过了，'),
      const DshEvent(seq: 7, kind: DshEventKind.text, text: '一个没挂。'),
      const DshEvent(seq: 8, kind: DshEventKind.usage, used: 12000),
      const DshEvent(seq: 9, kind: DshEventKind.done, stopReason: 'end_turn'),
    ];

void main() {
  group('机器话翻成人话', () {
    test('没配 key 时告诉她怎么解', () {
      const report = DshRunReport(
        ok: false,
        problem: 'Internal error: turn failed: llm-deepseek: no API key for provider route "deepseek-official"',
      );
      final text = report.forModel();
      expect(text, contains('DEEPSEEK_API_KEY'));
      expect(text, contains('没干成'));
    });

    test('找不到 dsh 命令', () {
      const report = DshRunReport(ok: false, problem: 'spawn dsh ENOENT');
      expect(report.forModel(), contains('没找到 dsh 命令'));
    });

    test('连不上工具箱服务', () {
      const report =
          DshRunReport(ok: false, problem: 'connect ECONNREFUSED 127.0.0.1:8090');
      expect(report.forModel(), contains('连不上电脑上的工具箱'));
    });

    test('看不懂的错原样带出来，别瞎解释', () {
      const report = DshRunReport(ok: false, problem: '它把 /tmp 删了');
      expect(report.forModel(), contains('它把 /tmp 删了'));
    });
  });

  group('交给电脑的收尾报告', () {
    test('干成了：说清用了多久、动过什么、它最后说了什么', () {
      final report = DshRunReport.fromEvents(_events(), seconds: 42);
      expect(report.ok, isTrue);
      expect(report.tools, <String>['pwsh', 'read']);
      expect(report.said, '测试全过了，一个没挂。');

      final text = report.forModel();
      expect(text, contains('电脑上干完了'));
      expect(text, contains('42 秒'));
      expect(text, contains('pwsh、read'));
      expect(text, contains('测试全过了'));
    });

    test('工具重复调用只记一次，最多八个', () {
      final events = <DshEvent>[
        for (var i = 0; i < 20; i++) DshEvent(seq: i, kind: DshEventKind.tool, title: i < 12 ? 'tool$i' : 'tool0'),
        const DshEvent(seq: 99, kind: DshEventKind.done, stopReason: 'end_turn'),
      ];
      final report = DshRunReport.fromEvents(events, seconds: 5);
      expect(report.tools.length, lessThanOrEqualTo(8));
      expect(report.tools.where((t) => t == 'tool0').length, 1);
    });

    test('没干成：不许装作完成了', () {
      final report = DshRunReport.fromEvents(
        <DshEvent>[
          const DshEvent(seq: 1, kind: DshEventKind.tool, title: 'pwsh'),
          const DshEvent(seq: 2, kind: DshEventKind.error, text: 'dsh 中途退出了（code 1）'),
        ],
        seconds: 9,
      );
      expect(report.ok, isFalse);
      final text = report.forModel();
      expect(text, contains('电脑上没干成'));
      expect(text, contains('中途退出'));
      expect(text, contains('别编结果'));
      expect(text, isNot(contains('干完了')));
    });

    test('叫停也算没干成', () {
      final report = DshRunReport.fromEvents(
        <DshEvent>[const DshEvent(seq: 1, kind: DshEventKind.done, stopReason: 'cancelled')],
        seconds: 3,
      );
      expect(report.ok, isFalse);
      expect(report.problem, contains('叫停'));
    });

    test('提权被拦：报告里要提到', () {
      final report = DshRunReport.fromEvents(
        <DshEvent>[
          const DshEvent(seq: 1, kind: DshEventKind.permission, title: '写 C:\\Windows\\x'),
          const DshEvent(seq: 2, kind: DshEventKind.error, text: '拒绝了'),
        ],
        seconds: 4,
      );
      expect(report.forModel(), contains('目录外面'));
    });

    test('长回答会被截断，别把上下文塞满', () {
      final long = 'x' * 4000;
      final report = DshRunReport.fromEvents(
        <DshEvent>[
          DshEvent(seq: 1, kind: DshEventKind.text, text: long),
          const DshEvent(seq: 2, kind: DshEventKind.done, stopReason: 'end_turn'),
        ],
        seconds: 1,
      );
      expect(report.forModel().length, lessThan(2000));
    });
  });

  group('审批策略传递', () {
    ToolboxClient build(Future<http.Response> Function(http.Request) handler) =>
        ToolboxClient(baseUrl: 'http://10.0.0.2:8091', token: 'k', client: MockClient(handler));

    test('setAutoApprove 把 allow 发过去', () async {
      late http.Request seen;
      final client = build((req) async {
        seen = req;
        return http.Response('{"ok":true}', 200);
      });
      await client.setAutoApprove(true);
      expect(seen.url.path, '/toolbox/dsh/auto');
      expect(jsonDecode(seen.body)['allow'], isTrue);
    });

    test('老桥没有 /auto 时抛 ToolboxError，调用方能兜住', () async {
      final client = build((req) async => http.Response('{"error":"没有这个工具"}', 404));
      await expectLater(client.setAutoApprove(true), throwsA(isA<ToolboxError>()));
    });

    test('state 里的 cursor 用来只取这次的事件', () async {
      final client = build((req) async => http.Response(
            '{"ready":true,"busy":false,"cursor":128}',
            200,
          ));
      expect((await client.state()).cursor, 128);
    });
  });

  group('把网关递给电脑上的 DSH', () {
    ToolboxClient build(Future<http.Response> Function(http.Request) handler) =>
        ToolboxClient(baseUrl: 'http://10.0.0.2:8091', token: 'k', client: MockClient(handler));

    test('provider 跟着任务一起过去（电脑就不用另配 key）', () async {
      late http.Request seen;
      final client = build((req) async {
        seen = req;
        return http.Response('{"taskId":"t1"}', 200);
      });
      await client.submit(
        '跑一遍测试',
        cwd: 'C:\\repo',
        provider: <String, String>{
          'baseUrl': 'https://gw.example/v1',
          'apiKey': 'sk-1',
          'model': 'jk/dsv4.1-flash',
        },
      );
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body['prompt'], '跑一遍测试');
      expect(body['cwd'], 'C:\\repo');
      expect((body['provider'] as Map)['model'], 'jk/dsv4.1-flash');
      expect((body['provider'] as Map)['apiKey'], 'sk-1');
    });

    test('没给 provider 就不塞这个字段，别把空壳发过去', () async {
      late http.Request seen;
      final client = build((req) async {
        seen = req;
        return http.Response('{"taskId":"t1"}', 200);
      });
      await client.submit('跑一遍测试');
      final body = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(body.containsKey('provider'), isFalse);
    });
  });
}
