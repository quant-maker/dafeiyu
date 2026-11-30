import 'dart:convert';

import 'package:feiyu/dsh/toolbox.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _event(String kind, [Map<String, dynamic> extra = const {}]) =>
    <String, dynamic>{'seq': 1, 'at': '2026-11-30T03:00:00.000Z', 'kind': kind, ...extra};

void main() {
  group('事件解析', () {
    test('每个种类都认得，不认识的落到 other', () {
      for (final k in <String>[
        'task',
        'booting',
        'ready',
        'session',
        'text',
        'thought',
        'tool',
        'tool_done',
        'usage',
        'plan',
        'config',
        'permission',
        'permission_answer',
        'permission_timeout',
        'note',
        'done',
        'error',
      ]) {
        expect(DshEventKind.parse(k).name.replaceAll('Done', 'Done'), isNotNull);
        expect(DshEventKind.parse(k), isNot(DshEventKind.other), reason: k);
      }
      expect(DshEventKind.parse('something-new'), DshEventKind.other);
    });

    test('文本、工具、用量、结束都取到值', () {
      final text = DshEvent.fromJson(_event('text', {'text': '当前目录只有一个文件'}));
      expect(text.kind, DshEventKind.text);
      expect(text.text, contains('一个文件'));

      final tool = DshEvent.fromJson(_event('tool', {'toolId': 'call_1', 'title': 'glob', 'status': 'in_progress'}));
      expect(tool.title, 'glob');
      expect(tool.toolId, 'call_1');

      final done = DshEvent.fromJson(_event('tool_done', {'toolId': 'call_1', 'text': 'hello.txt'}));
      expect(done.text, 'hello.txt');

      final usage = DshEvent.fromJson(_event('usage', {'used': 6436, 'size': 262144}));
      expect(usage.used, 6436);

      final finish = DshEvent.fromJson(_event('done', {'stopReason': 'end_turn'}));
      expect(finish.stopReason, 'end_turn');
    });

    test('超长工具输出会被截断，别把内存撑爆', () {
      final long = 'x' * 9000;
      final e = DshEvent.fromJson(_event('tool_done', {'text': long}));
      expect(e.text.length, lessThanOrEqualTo(4001));
      expect(e.text.endsWith('…'), isTrue);
    });

    test('审批：能分出允许和拒绝两个键', () {
      final e = DshEvent.fromJson(_event('permission', {
        'requestId': 7,
        'title': '写文件 notes.md',
        'detail': '{"path":"notes.md"}',
        'options': [
          {'optionId': 'allow_once', 'name': '允许一次', 'kind': 'allow_once'},
          {'optionId': 'reject_once', 'name': '拒绝', 'kind': 'reject_once'},
        ],
      }));
      expect(e.kind, DshEventKind.permission);
      expect(e.permission!.requestId, 7);
      expect(e.permission!.allowId, 'allow_once');
      expect(e.permission!.rejectId, 'reject_once');
    });

    test('没有 options 的审批不会崩，两个键都是 null', () {
      final e = DshEvent.fromJson(_event('permission', {'requestId': 3, 'title': '?'}));
      expect(e.permission!.allowId, isNull);
      expect(e.permission!.rejectId, isNull);
    });
  });

  group('分页与状态', () {
    test('events 分页读出 cursor / busy / ready', () {
      final page = ToolboxPage.fromJson(<String, dynamic>{
        'cursor': 42,
        'busy': true,
        'ready': true,
        'events': <dynamic>[
          _event('text', {'text': 'a'}),
          _event('text', {'text': 'b'}),
        ],
      });
      expect(page.cursor, 42);
      expect(page.busy, isTrue);
      expect(page.events, hasLength(2));
    });

    test('state 里的当前任务和待审批数', () {
      final st = ToolboxState.fromJson(<String, dynamic>{
        'ready': true,
        'busy': true,
        'root': 'C:\\work',
        'model': '["ai-gateway","jk/dsv4.1-flash"]',
        'current': <String, dynamic>{'taskId': 't1', 'prompt': '跑测试'},
        'pending': <dynamic>[
          {'requestId': 1},
        ],
      });
      expect(st.busy, isTrue);
      expect(st.currentTask, '跑测试');
      expect(st.pending, 1);
    });

    test('空 state 不炸', () {
      final st = ToolboxState.fromJson(<String, dynamic>{});
      expect(st.ready, isFalse);
      expect(st.currentTask, '');
    });

    test('连续碎片拼成一段，空的不产出', () {
      expect(mergeTexts(['你', '好', '']), <String>['你好']);
      expect(mergeTexts(<String>['  ', '']), isEmpty);
    });
  });

  group('客户端', () {
    ToolboxClient build(Future<http.Response> Function(http.Request) handler) =>
        ToolboxClient(baseUrl: 'http://192.168.1.7:8091/', token: 'tk', client: MockClient(handler));

    test('带口令、路径不带双斜杠', () async {
      late http.Request seen;
      final client = build((req) async {
        seen = req;
        return http.Response(jsonEncode(<String, dynamic>{'ready': false, 'busy': false}), 200);
      });
      await client.state();
      expect(seen.url.toString(), 'http://192.168.1.7:8091/toolbox/dsh/state');
      expect(seen.headers['x-feiyu-token'], 'tk');
    });

    test('提交任务带上 prompt，返回任务号', () async {
      final client = build((req) async {
        expect(jsonDecode(req.body)['prompt'], '跑测试');
        return http.Response(jsonEncode(<String, dynamic>{'taskId': 't9'}), 200);
      });
      expect(await client.submit('跑测试'), 't9');
    });

    test('409 忙 -> 把服务端的话原样抛出来', () async {
      final client = build((req) async => http.Response.bytes(
            utf8.encode(jsonEncode(<String, dynamic>{'error': '上一件事还没干完'})),
            409,
          ));
      await expectLater(
        client.submit('再来一件'),
        throwsA(isA<ToolboxError>().having((e) => e.message, 'message', contains('还没干完'))),
      );
    });

    test('连不上时给的是人话，不是 SocketException', () async {
      final client = build((req) async => throw const FormatException('boom'));
      await expectLater(
        client.state(),
        throwsA(isA<ToolboxError>().having((e) => e.message, 'message', contains('连不上工具箱'))),
      );
    });

    test('进程里的 500 也会被翻成人话', () async {
      final client = build((req) async => http.Response('not json', 500));
      await expectLater(client.state(), throwsA(isA<ToolboxError>()));
    });
  });
}
