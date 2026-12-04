import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:feiyu/companion/image_shrink.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> _png(int w, int h) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final ui.Canvas c = ui.Canvas(rec);
  c.drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF204060),
  );
  final ui.Image img = await rec.endRecording().toImage(w, h);
  final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  test('大图缩到长边 1280', () async {
    final Uint8List src = await _png(2560, 1440);
    final Uint8List? out = await shrinkForChat(src);
    expect(out, isNotNull);
    final ui.Codec codec = await ui.instantiateImageCodec(out!);
    final ui.Image img = (await codec.getNextFrame()).image;
    expect(img.width, 1280);
    expect(img.height, 720);
    img.dispose();
  });

  test('小图原样返回，不重新编码', () async {
    final Uint8List src = await _png(64, 48);
    final Uint8List? out = await shrinkForChat(src);
    expect(identical(out, src), isTrue);
  });

  test('竖图按高度缩', () async {
    final Uint8List src = await _png(900, 2400);
    final Uint8List? out = await shrinkForChat(src);
    final ui.Image img =
        (await (await ui.instantiateImageCodec(out!)).getNextFrame()).image;
    expect(img.height, 1280);
    expect(img.width, 480);
    img.dispose();
  });
}
