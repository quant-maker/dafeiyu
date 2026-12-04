import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:feiyu/companion/shot_compare.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Uint8List> _png(void Function(ui.Canvas) paint, int w, int h) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final ui.Canvas c = ui.Canvas(rec);
  paint(c);
  final ui.Image img =
      await rec.endRecording().toImage(w, h);
  final ByteData? data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  test('纯色截图算空图', () async {
    final Uint8List flat = await _png((ui.Canvas c) {
      c.drawRect(
        const ui.Rect.fromLTWH(0, 0, 64, 64),
        ui.Paint()..color = const ui.Color(0xFF000000),
      );
    }, 64, 64);
    expect(await looksBlank(flat), isTrue);
  });

  test('有内容的截图不算空图', () async {
    final Uint8List busy = await _png((ui.Canvas c) {
      c.drawRect(
        const ui.Rect.fromLTWH(0, 0, 64, 64),
        ui.Paint()..color = const ui.Color(0xFF101820),
      );
      for (int i = 0; i < 8; i++) {
        c.drawRect(
          ui.Rect.fromLTWH(i * 7.0, i * 6.0, 12, 18),
          ui.Paint()..color = ui.Color(0xFF000000 + i * 0x1A2B3C),
        );
      }
    }, 64, 64);
    expect(await looksBlank(busy), isFalse);
  });

  test('解不开的字节算空图', () async {
    expect(await looksBlank(Uint8List.fromList(<int>[1, 2, 3, 4])), isTrue);
  });
}
