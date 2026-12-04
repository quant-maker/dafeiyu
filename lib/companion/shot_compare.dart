/// 把「参考图」和「她做出来的样子」拼成一张对比图。
///
/// 一次请求只带一张图（上下文里只保留最近那一张），所以不能分两条发。
/// 左参考、右成品，她自己一眼就能看出比例差在哪。
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

/// 拼一张左右对比图。任何一边解不开就返回 null（别拿半张图骗她）。
Future<Uint8List?> composeSideBySide(
  Uint8List left,
  Uint8List right, {
  String leftLabel = '参考',
  String rightLabel = '她做的',
}) async {
  final ui.Image? a = await _decode(left);
  final ui.Image? b = await _decode(right);
  if (a == null || b == null) return null;

  const double h = 760;
  const double gap = 18;
  const double pad = 18;
  const double labelH = 40;

  final double aw = a.width * (h / a.height);
  final double bw = b.width * (h / b.height);
  final int w = (aw + bw + gap + pad * 2).round();
  final int ht = (h + labelH + pad * 2).round();

  final ui.PictureRecorder rec = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(rec);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), ht.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF0B1114),
  );

  final ui.Rect ra = ui.Rect.fromLTWH(pad, pad + labelH, aw, h);
  final ui.Rect rb = ui.Rect.fromLTWH(pad + aw + gap, pad + labelH, bw, h);
  canvas.drawImageRect(
      a, ui.Rect.fromLTWH(0, 0, a.width.toDouble(), a.height.toDouble()), ra,
      ui.Paint()..filterQuality = ui.FilterQuality.high);
  canvas.drawImageRect(
      b, ui.Rect.fromLTWH(0, 0, b.width.toDouble(), b.height.toDouble()), rb,
      ui.Paint()..filterQuality = ui.FilterQuality.high);

  _text(canvas, leftLabel, pad + 2, pad + 8);
  _text(canvas, rightLabel, pad + aw + gap + 2, pad + 8);
  canvas.drawLine(
    ui.Offset(pad + aw + gap / 2, pad + labelH),
    ui.Offset(pad + aw + gap / 2, pad + labelH + h),
    ui.Paint()
      ..color = const ui.Color(0x33FFFFFF)
      ..strokeWidth = 1,
  );

  final ui.Image out = await rec
      .endRecording()
      .toImage(w, ht);
  final ByteData? png = await out.toByteData(format: ui.ImageByteFormat.png);
  a.dispose();
  b.dispose();
  out.dispose();
  return png?.buffer.asUint8List();
}

void _text(ui.Canvas canvas, String s, double x, double y) {
  final ui.ParagraphBuilder pb = ui.ParagraphBuilder(ui.ParagraphStyle(
    fontSize: 20,
    fontWeight: ui.FontWeight.w700,
  ))
    ..pushStyle(ui.TextStyle(color: const ui.Color(0xFFE8F1EE)))
    ..addText(s);
  final ui.Paragraph p = pb.build()..layout(const ui.ParagraphConstraints(width: 400));
  canvas.drawParagraph(p, ui.Offset(x, y));
}

/// 这张截图是不是「什么都没有」。
///
/// 后台渲染失败时浏览器不会报错，只会交回一张纯色图（通常是黑的）。
/// 那种图送给她看，她会认真地对着黑屏评价「整体比例不错」——比报错更糟。
/// 所以按像素判断：超过 97% 的像素落在最亮的那一档，就当空图。
Future<bool> looksBlank(Uint8List bytes) async {
  final ui.Image? img = await _decode(bytes);
  if (img == null) return true;
  final ByteData? raw =
      await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  if (raw == null) return true;

  final Uint8List px = raw.buffer.asUint8List();
  const int step = 4 * 37; // 抽样，不必每个像素都看
  int total = 0;
  int same = 0;
  int refR = -1;
  int refG = -1;
  int refB = -1;
  for (int i = 0; i + 3 < px.length; i += step) {
    final int r = px[i];
    final int g = px[i + 1];
    final int b = px[i + 2];
    if (refR < 0) {
      refR = r;
      refG = g;
      refB = b;
      total = 1;
      same = 1;
      continue;
    }
    total++;
    if ((r - refR).abs() + (g - refG).abs() + (b - refB).abs() <= 12) same++;
  }
  if (total < 16) return true;
  return same * 100 >= total * 97;
}

Future<ui.Image?> _decode(Uint8List bytes) async {
  try {
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    final ui.FrameInfo frame = await codec.getNextFrame();
    return frame.image;
  } catch (_) {
    return null;
  }
}
