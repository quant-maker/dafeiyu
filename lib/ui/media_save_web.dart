// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter

import 'dart:html' as html;
import 'dart:typed_data';

import 'media_ext.dart';

/// 浏览器里没有"相册"，所以改成触发一次下载：图片、视频都走同一条。
Future<String?> saveMediaBytes(
  Uint8List bytes, {
  String? ext,
  String prefix = 'moss',
}) async {
  final String kind = ext ?? sniffMediaExt(bytes);
  final String name = mediaFileName(kind, prefix: prefix);
  final String mime = switch (kind) {
    'png' => 'image/png',
    'jpg' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'mp4' => 'video/mp4',
    'webm' => 'video/webm',
    _ => 'application/octet-stream',
  };
  final html.Blob blob = html.Blob(<Object>[bytes], mime);
  final String url = html.Url.createObjectUrlFromBlob(blob);
  final html.AnchorElement anchor = html.AnchorElement(href: url)..download = name;
  anchor.click();
  html.Url.revokeObjectUrl(url);
  return '已开始下载 $name';
}
