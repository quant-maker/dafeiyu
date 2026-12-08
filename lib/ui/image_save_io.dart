import 'dart:typed_data';

import 'media_save.dart';

/// 老接口：只存一张图。现在统一走 [saveMediaBytes]——手机上直接进相册。
Future<String?> saveImageBytes(Uint8List bytes, {String prefix = 'moss'}) =>
    saveMediaBytes(bytes, prefix: prefix);
