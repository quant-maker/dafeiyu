import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moss/diag/vision_probe.dart';

void main() {
  group('从回复里认数字', () {
    test('只回一个数字', () {
      expect(parseProbeCount('5'), 5);
    });

    test('写在句子里也认', () {
      expect(parseProbeCount('图里有 5 个圆。'), 5);
      expect(parseProbeCount('共有7个黑色实心圆'), 7);
    });

    test('没数字就是没答', () {
      expect(parseProbeCount('我看不到这张图'), isNull);
      expect(parseProbeCount(''), isNull);
    });

    test('先说标点再说数字也认', () {
      expect(parseProbeCount('答案：3'), 3);
    });
  });

  group('结论判定', () {
    test('答对了 = 看得见', () {
      expect(classifyProbe(expected: 5, answered: 5), VisionProbeOutcome.sees);
    });

    test('答了个数但不对 = 看不太准', () {
      expect(classifyProbe(expected: 5, answered: 3), VisionProbeOutcome.unsure);
    });

    test('没数字 = 看不见', () {
      expect(classifyProbe(expected: 5, answered: null), VisionProbeOutcome.blind);
    });
  });

  group('请求体', () {
    test('图片走 data URL，和平时发图一个形状', () {
      final body = probeRequestBody(model: 'dsv4.1-flash', base64Png: 'AAA');
      expect(body['model'], 'dsv4.1-flash');
      expect(body['stream'], false);
      final messages = body['messages'] as List;
      final content = (messages.first as Map)['content'] as List;
      expect((content[0] as Map)['type'], 'text');
      expect((content[1] as Map)['type'], 'image_url');
      final url = ((content[1] as Map)['image_url'] as Map)['url'] as String;
      expect(url.startsWith('data:image/png;base64,'), isTrue);
      expect(url.endsWith('AAA'), isTrue);
    });
  });

  group('当场画图', () {
    test('画出来是一张能用的 PNG，圆数在 3~7', () async {
      final probe = await renderProbeImage(random: Random(7));
      expect(probe.count, inInclusiveRange(3, 7));
      expect(probe.png.sublist(0, 8), <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(probe.png.length, greaterThan(400));
    });

    test('同一个种子画出来一样，换种子会变', () async {
      final a = await renderProbeImage(random: Random(1));
      final b = await renderProbeImage(random: Random(1));
      final c = await renderProbeImage(random: Random(9));
      expect(a.png, b.png);
      expect(a.png, isNot(c.png));
    });
  });

  group('发一次请求', () {
    Future<({Uint8List png, int count})> fixedImage(int seed) =>
        renderProbeImage(random: Random(seed));

    test('模型答对 → 结论是看得见', () async {
      final probe = await fixedImage(3);
      final client = MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final content = ((body['messages'] as List).first as Map)['content'] as List;
        expect((content[1] as Map)['type'], 'image_url');
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': '${probe.count}'},
              },
            ],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });
      final report = await probeVision(
        baseUrl: 'https://example.com/v1',
        apiKey: 'k',
        model: 'm',
        client: client,
        imageFactory: () async => probe,
      );
      expect(report.outcome, VisionProbeOutcome.sees);
      expect(report.answered, probe.count);
      expect(report.statusCode, 200);
      expect(report.png, isNotNull);
      expect(report.summary, contains('能看图'));
    });

    test('答错 → 结论是看不太准', () async {
      final probe = await fixedImage(4);
      final wrong = probe.count == 9 ? 8 : probe.count + 1;
      final client = MockClient((req) async => http.Response.bytes(
            utf8.encode(jsonEncode({
              'choices': [
                {
                  'message': {'role': 'assistant', 'content': '$wrong'},
                },
              ],
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ));
      final report = await probeVision(
        baseUrl: 'https://example.com/v1',
        apiKey: 'k',
        model: 'm',
        client: client,
        imageFactory: () async => probe,
      );
      expect(report.outcome, VisionProbeOutcome.unsure);
      expect(report.answered, wrong);
    });

    test('接口拒收图片 → 结论是看不见，并且带上 HTTP 码', () async {
      final probe = await fixedImage(5);
      final client = MockClient((req) async => http.Response.bytes(
            utf8.encode('{"error":"image not supported"}'),
            400,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ));
      final report = await probeVision(
        baseUrl: 'https://example.com/v1/',
        apiKey: 'k',
        model: 'm',
        client: client,
        imageFactory: () async => probe,
      );
      expect(report.outcome, VisionProbeOutcome.blind);
      expect(report.statusCode, 400);
      expect(report.summary, contains('HTTP 400'));
    });

    test('模型说看不到 → 结论是看不见', () async {
      final probe = await fixedImage(2);
      final client = MockClient((req) async => http.Response.bytes(
            utf8.encode(jsonEncode({
              'choices': [
                {
                  'message': {'role': 'assistant', 'content': '我无法查看图片'},
                },
              ],
            })),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ));
      final report = await probeVision(
        baseUrl: 'https://example.com/v1',
        apiKey: 'k',
        model: 'm',
        client: client,
        imageFactory: () async => probe,
      );
      expect(report.outcome, VisionProbeOutcome.blind);
      expect(report.answered, isNull);
      expect(report.summary, contains('没有给出数字'));
    });

    test('连不上 → 结论单独一档，不冤枉模型', () async {
      final probe = await fixedImage(6);
      final client = MockClient((req) async => throw http.ClientException('boom'));
      final report = await probeVision(
        baseUrl: 'https://example.com/v1',
        apiKey: 'k',
        model: 'm',
        client: client,
        imageFactory: () async => probe,
      );
      expect(report.outcome, VisionProbeOutcome.unreachable);
      expect(report.summary, contains('没连上'));
    });
  });
}
