// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter

import 'dart:typed_data';

import 'media_save.dart';

/// 老接口：只存一张图。现在统一走 [saveMediaBytes]（会按文件头选扩展名）。
Future<String?> saveImageBytes(Uint8List bytes, {String prefix = 'moss'}) =>
    saveMediaBytes(bytes, prefix: prefix);
