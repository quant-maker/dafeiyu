/// 安卓/桌面：系统剪贴板里没有「图片」这个概念给 Dart 用，
/// 只能问原生要（见 MainActivity 里的 feiyu/clipboard 通道）。
library;

import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('feiyu/clipboard');

/// 没有粘贴事件可挂，靠「粘贴图片」那一项主动去读。
void Function() listenClipboardImages(void Function(Uint8List bytes) onImage) {
  return () {};
}

Future<Uint8List?> readClipboardImage() async {
  try {
    final Object? raw = await _channel.invokeMethod<Object?>('image');
    if (raw is Uint8List) return raw;
    if (raw is List<int>) return Uint8List.fromList(raw);
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
  return null;
}

/// 能不能读到图要跑一次才知道，这里按「有通道就用」处理，
/// 读不到时给一句老实的话（见 main.dart 的提示）。
const bool clipboardImageSupported = true;
