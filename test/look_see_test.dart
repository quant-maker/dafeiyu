import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:feiyu/companion/ref_image.dart';
import 'package:feiyu/companion/ref_pick.dart';
import 'package:feiyu/companion/shot_bridge.dart';
import 'package:feiyu/companion/shot_compare.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> _png(int w, int h, Colorish color) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final ui.Canvas c = ui.Canvas(rec);
  c.drawRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..color = ui.Color(color.value));
  final ui.Image img = await rec.endRecording().toImage(w, h);
  final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class Colorish {
  const Colorish(this.value);
  final int value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('截图回来的数据能解开', () {
    final Uint8List fake = Uint8List.fromList(List<int>.generate(200, (i) => i));
    final String b64 = base64Encode(fake);

    test('data URL', () {
      expect(decodeShotData('data:image/png;base64,$b64'), fake);
    });

    test('runJavaScript 风格的带引号字符串', () {
      expect(decodeShotData(jsonEncode(b64)), fake);
    });

    test('裸 base64', () {
      expect(decodeShotData(b64), fake);
    });

    test('空的/太短的不当图', () {
      expect(decodeShotData(''), isNull);
      expect(decodeShotData('data:image/png;base64,'), isNull);
      expect(decodeShotData('not-base64!!!'), isNull);
    });
  });

  group('对比图', () {
    test('左参考右成品，宽高按比例拼', () async {
      final Uint8List a = await _png(400, 800, const Colorish(0xFF7B58B8));
      final Uint8List b = await _png(800, 800, const Colorish(0xFF00FF00));
      final Uint8List? out =
          await composeSideBySide(a, b, leftLabel: '参考', rightLabel: '她做的');
      expect(out, isNotNull);
      final ui.Codec codec = await ui.instantiateImageCodec(out!);
      final ui.FrameInfo f = await codec.getNextFrame();
      // 高度固定 760 + 标题 40 + 内边距 36；宽度 = 380 + 760 + 18 + 36
      expect(f.image.height, 760 + 40 + 36);
      expect(f.image.width, (400 * (760 / 800) + 800 * (760 / 800) + 18 + 36).round());
    });

    test('有一边解不开就返回 null，不拿半张图骗人', () async {
      final Uint8List a = await _png(100, 100, const Colorish(0xFF112233));
      expect(await composeSideBySide(a, Uint8List.fromList(<int>[1, 2, 3])), isNull);
    });
  });

  group('对话里的图就是参考图', () {
    bool usable(String s) => s.length >= 8 && s != 'broken';

    test('取最新一张能用的', () {
      expect(newestUsableImage(<String?>[null, 'aaaaaaaa', 'bbbbbbbb'], usable), 'bbbbbbbb');
    });

    test('跳过坏图、空串和 null', () {
      expect(newestUsableImage(<String?>['aaaaaaaa', 'broken', '', null], usable), 'aaaaaaaa');
    });

    test('一张都没有就 null', () {
      expect(newestUsableImage(<String?>[null, ''], usable), isNull);
    });
  });

  group('参考图', () {
    test('认 PNG/JPEG/GIF/WebP，其它不认', () {
      expect(imageMimeOf(Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0, 0, 0, 0, 0])),
          'image/png');
      expect(imageMimeOf(Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0])),
          'image/jpeg');
      expect(
          imageMimeOf(Uint8List.fromList(<int>[
            0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50,
          ])),
          'image/webp');
      expect(imageMimeOf(Uint8List.fromList(List<int>.filled(20, 0x41))), isNull);
    });

    test('og:image 优先，属性顺序反过来也认', () {
      const html1 = '<meta property="og:image" content="https://a/x.jpg">';
      expect(findImageUrl(html1, Uri.parse('https://a/p')), 'https://a/x.jpg');
      const html2 = "<meta content='/img/cover.png' name='og:image'>";
      expect(findImageUrl(html2, Uri.parse('https://b/page/1')), 'https://b/img/cover.png');
    });

    test('没有 og:image 就退到第一张图', () {
      const html = '<img src="pic/a.png"><img src="pic/b.jpg">';
      expect(findImageUrl(html, Uri.parse('https://c/d/e')), 'https://c/d/pic/a.png');
    });

    test('什么都没有就 null', () {
      expect(findImageUrl('<p>hi</p>', Uri.parse('https://d/')), isNull);
    });
  });
}
