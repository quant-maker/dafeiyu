/// 发进对话的图片先缩一缩。
///
/// 粘贴来的截图经常是 1920×1080、两三兆：base64 之后直接进上下文，
/// 既费 token 也拖慢每一轮。选图那条路（ImagePicker）本来就有 1280 上限，
/// 粘贴这条路得自己补上。
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

/// 缩到长边不超过 [maxSide]。已经够小就原样返回，不做无谓的重编码。
Future<Uint8List?> shrinkForChat(Uint8List bytes, {int maxSide = 1280}) async {
  final ui.Codec codec = await ui.instantiateImageCodec(bytes);
  final ui.FrameInfo frame = await codec.getNextFrame();
  final ui.Image src = frame.image;

  final int longest = src.width > src.height ? src.width : src.height;
  if (bytes.length <= 400 * 1024 && longest <= maxSide) {
    src.dispose();
    return bytes;
  }

  final int targetW;
  final int targetH;
  if (src.width >= src.height) {
    targetW = maxSide;
    targetH = (src.height * maxSide / src.width).round();
  } else {
    targetH = maxSide;
    targetW = (src.width * maxSide / src.height).round();
  }

  final ui.PictureRecorder rec = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(rec);
  canvas.drawImageRect(
    src,
    ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final ui.Image out = await rec
      .endRecording()
      .toImage(targetW.clamp(1, targetW), targetH.clamp(1, targetH));
  final ByteData? png = await out.toByteData(format: ui.ImageByteFormat.png);
  src.dispose();
  out.dispose();
  return png?.buffer.asUint8List();
}
