/// 「这个模型到底能不能看图」——用一张当场画出来的图去问。
///
/// 为什么要测：App 里只要给消息挂上 `image_url`，请求就会照发；至于对面
/// 是把这个 part 真读了、还是当垃圾丢掉、还是直接 400，客户端一概不知道。
/// 三种情况在聊天里看起来都像「他好像没看懂」，分不清是模型不行还是自己问得差。
///
/// 测法刻意做得笨：画 N 个纯黑实心圆（N 每次随机 3~7），问「几个圆，只回数字」。
/// 答对 = 真看见了；答错但答了个数字 = 可能看见但读不准 / 或者是在瞎猜；
/// 一个数字都没有 = 多半根本没收到图。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

/// 探测结论。
enum VisionProbeOutcome {
  /// 答对了：这个模型确实能看见图。
  sees,

  /// 答了个数字但不对：要么看得糊，要么是瞎猜。
  unsure,

  /// 一个数字都没有，或者接口直接拒绝了图片。
  blind,

  /// 连不上、超时、Key 不对这类，跟视觉能力无关。
  unreachable,
}

/// 探测结果。字段都为给人看的准备，`toString` 不参与逻辑。
class VisionProbeReport {
  const VisionProbeReport({
    required this.outcome,
    required this.expected,
    required this.millis,
    required this.imageBytes,
    this.answered,
    this.reply = '',
    this.error,
    this.statusCode,
    this.png,
  });

  final VisionProbeOutcome outcome;

  /// 图里实际画了几个圆。
  final int expected;

  /// 模型答出来的数字；没答出数字就是 null。
  final int? answered;

  final int millis;
  final int imageBytes;
  final String reply;

  /// 请求层面的错（超时、HTTP 码、解析失败）。
  final String? error;
  final int? statusCode;

  /// 这次探测实际发出去的那张图。设置页拿来给主人看「我发的是这个」。
  final Uint8List? png;

  bool get ok => outcome == VisionProbeOutcome.sees;

  /// 一句话结论，设置页直接显示这个。
  String get summary {
    switch (outcome) {
      case VisionProbeOutcome.sees:
        return '能看图：图里 $expected 个圆，他答对了（${(millis / 1000).toStringAsFixed(1)} 秒）';
      case VisionProbeOutcome.unsure:
        return '看不太准：图里 $expected 个圆，他答了 $answered 个';
      case VisionProbeOutcome.blind:
        if (statusCode != null && statusCode != 200) {
          return '这个接口不收图片（HTTP $statusCode）${error == null ? '' : '：$error'}';
        }
        final said = reply.trim();
        return said.isEmpty
            ? '他没有回答，多半是没收到图'
            : '他没有给出数字，多半是没收到图（他回的是「${_clip(said)}」）';
      case VisionProbeOutcome.unreachable:
        return '没连上：${error ?? '未知错误'}';
    }
  }

  static String _clip(String s, [int max = 40]) {
    final oneLine = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return oneLine.length <= max ? oneLine : '${oneLine.substring(0, max)}…';
  }
}

/// 给模型的问法：只许回一个数字，别给发挥空间。
const String kVisionProbePrompt = '这张图里有几个纯黑色实心圆？只回一个阿拉伯数字，不要解释。';

/// 生成探测用的图：白底 + 随机数量的黑圆。
///
/// 圆画在 3×3 网格的随机格子里，所以不会叠在一起，数量一眼能数清。
/// 每次都换数量和位置，背答案没用。
Future<({Uint8List png, int count})> renderProbeImage({Random? random, int size = 320}) async {
  final rnd = random ?? Random();
  final count = 3 + rnd.nextInt(5); // 3..7
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final s = size.toDouble();

  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, s, s),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );

  // 9 个格子洗牌后取 count 个
  final cells = List<int>.generate(9, (i) => i)..shuffle(rnd);
  final cell = s / 3;
  final radius = cell * 0.24;
  final black = ui.Paint()..color = const ui.Color(0xFF141414);
  for (final idx in cells.take(count)) {
    final cx = (idx % 3) * cell + cell / 2;
    final cy = (idx ~/ 3) * cell + cell / 2;
    // 抖动别太大，免得贴边
    final jitter = cell * 0.06;
    final dx = (rnd.nextDouble() * 2 - 1) * jitter;
    final dy = (rnd.nextDouble() * 2 - 1) * jitter;
    canvas.drawCircle(ui.Offset(cx + dx, cy + dy), radius, black);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  if (bytes == null) {
    throw StateError('画不出探测图');
  }
  return (png: bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes), count: count);
}

/// 请求体：和 App 平时发图的形状完全一致，这样测出来的就是真实链路。
Map<String, dynamic> probeRequestBody({
  required String model,
  required String base64Png,
}) {
  return <String, dynamic>{
    'model': model,
    'stream': false,
    'max_tokens': 16,
    'temperature': 0,
    'messages': <Map<String, dynamic>>[
      <String, dynamic>{
        'role': 'user',
        'content': <Map<String, dynamic>>[
          <String, dynamic>{'type': 'text', 'text': kVisionProbePrompt},
          <String, dynamic>{
            'type': 'image_url',
            'image_url': <String, dynamic>{'url': 'data:image/png;base64,$base64Png'},
          },
        ],
      },
    ],
  };
}

/// 从回复里捞第一个 0~99 的数字。
///
/// 有的模型会写「图中有5个圆」，有的会写「5」，都算 5。
int? parseProbeCount(String reply) {
  final m = RegExp(r'\d{1,2}').firstMatch(reply);
  if (m == null) return null;
  final n = int.tryParse(m.group(0)!);
  if (n == null || n < 0 || n > 99) return null;
  return n;
}

/// 纯判定逻辑，单独抽出来是为了能测。
VisionProbeOutcome classifyProbe({required int expected, required int? answered}) {
  if (answered == null) return VisionProbeOutcome.blind;
  return answered == expected ? VisionProbeOutcome.sees : VisionProbeOutcome.unsure;
}

/// 真正发一次请求。
///
/// 失败不抛异常，什么情况都折进 [VisionProbeReport]，设置页只负责显示。
Future<VisionProbeReport> probeVision({
  required String baseUrl,
  required String apiKey,
  required String model,
  http.Client? client,
  Duration timeout = const Duration(seconds: 25),
  Random? random,
  Future<({Uint8List png, int count})> Function()? imageFactory,
}) async {
  final started = DateTime.now();
  int elapsed() => DateTime.now().difference(started).inMilliseconds;

  final probe = await (imageFactory?.call() ?? renderProbeImage(random: random));
  final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;

  final ownClient = client ?? http.Client();
  try {
    final body = jsonEncode(probeRequestBody(
      model: model,
      base64Png: base64Encode(probe.png),
    ));
    final req = http.Request('POST', Uri.parse('$base/chat/completions'))
      ..headers.addAll(<String, String>{
        'content-type': 'application/json',
        'authorization': 'Bearer $apiKey',
      })
      ..body = body;

    final resp = await ownClient.send(req).timeout(timeout);
    final text = await resp.stream.bytesToString().timeout(timeout);

    if (resp.statusCode != 200) {
      return VisionProbeReport(
        outcome: VisionProbeOutcome.blind,
        expected: probe.count,
        millis: elapsed(),
        imageBytes: probe.png.length,
        png: probe.png,
        statusCode: resp.statusCode,
        error: text.length > 160 ? text.substring(0, 160) : text,
      );
    }

    String reply = '';
    try {
      final decoded = jsonDecode(text) as Map<String, dynamic>;
      final choices = decoded['choices'];
      if (choices is List && choices.isNotEmpty) {
        final first = choices.first;
        if (first is Map) {
          final msg = first['message'];
          if (msg is Map) {
            final c = msg['content'];
            reply = c is String ? c : c == null ? '' : jsonEncode(c);
          }
        }
      }
    } catch (e) {
      return VisionProbeReport(
        outcome: VisionProbeOutcome.blind,
        expected: probe.count,
        millis: elapsed(),
        imageBytes: probe.png.length,
        png: probe.png,
        statusCode: 200,
        error: '返回的不是 JSON：${e.toString()}',
      );
    }

    final answered = parseProbeCount(reply);
    return VisionProbeReport(
      outcome: classifyProbe(expected: probe.count, answered: answered),
      expected: probe.count,
      answered: answered,
      millis: elapsed(),
      imageBytes: probe.png.length,
      png: probe.png,
      reply: reply,
      statusCode: 200,
    );
  } on TimeoutException {
    return VisionProbeReport(
      outcome: VisionProbeOutcome.unreachable,
      expected: probe.count,
      millis: elapsed(),
      imageBytes: probe.png.length,
      png: probe.png,
      error: '超时（${timeout.inSeconds} 秒没回）',
    );
  } catch (e) {
    return VisionProbeReport(
      outcome: VisionProbeOutcome.unreachable,
      expected: probe.count,
      millis: elapsed(),
      imageBytes: probe.png.length,
      png: probe.png,
      error: e.toString(),
    );
  } finally {
    if (client == null) ownClient.close();
  }
}
