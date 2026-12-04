/// 从网上下载一张参考图。
///
/// web 上直接跨域取图会被 CORS 拦（而且画上去就污染了 canvas，`toDataURL` 也会废）
/// 所以网页版走本机服务端的 `/img?url=` 代理；安卓直连。
library;

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

/// 认字节头，不认 content-type（很多站点给的是 octet-stream）。
String? imageMimeOf(Uint8List b) {
  if (b.length < 12) return null;
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'image/gif';
  if (b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 &&
      b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

const int kMaxRefBytes = 8 * 1024 * 1024;

/// 下载一张图；不是图、太大、失败都给 null。
Future<Uint8List?> downloadImage(String url, {Duration? timeout}) async {
  final Uri? parsed = Uri.tryParse(url.trim());
  if (parsed == null || !(parsed.scheme == 'http' || parsed.scheme == 'https')) {
    return null;
  }
  final Uri target = kIsWeb
      ? Uri.parse('${Uri.base.origin}/img?url=${Uri.encodeComponent(parsed.toString())}')
      : parsed;
  try {
    final http.Response r = await http
        .get(target, headers: const <String, String>{
          'user-agent': 'Mozilla/5.0 (compatible; feiyu/1.0)',
          'accept': 'image/*,*/*',
        })
        .timeout(timeout ?? const Duration(seconds: 45));
    if (r.statusCode != 200) return null;
    final Uint8List bytes = r.bodyBytes;
    if (bytes.length > kMaxRefBytes) return null;
    if (imageMimeOf(bytes) == null) return null;
    return bytes;
  } catch (_) {
    return null;
  }
}

/// 从一段网页里找最像「主图」的那张：og:image 优先，其次第一张够大的 img。
String? findImageUrl(String pageHtml, Uri base) {
  final RegExp og = RegExp(
    r'''<meta[^>]+(?:property|name)\s*=\s*["']og:image(?::url)?["'][^>]*content\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  );
  final RegExp ogAlt = RegExp(
    r'''<meta[^>]+content\s*=\s*["']([^"']+)["'][^>]*(?:property|name)\s*=\s*["']og:image(?::url)?["']''',
    caseSensitive: false,
  );
  for (final RegExp re in <RegExp>[og, ogAlt]) {
    final RegExpMatch? m = re.firstMatch(pageHtml);
    if (m != null) {
      final Uri? abs = Uri.tryParse(base.resolve(m.group(1)!.trim()).toString());
      if (abs != null) return abs.toString();
    }
  }
  final RegExp img = RegExp(
    r'''<img[^>]+src\s*=\s*["']([^"']+\.(?:png|jpe?g|webp))["']''',
    caseSensitive: false,
  );
  final RegExpMatch? m = img.firstMatch(pageHtml);
  if (m == null) return null;
  final Uri? abs = Uri.tryParse(base.resolve(m.group(1)!.trim()).toString());
  return abs?.toString();
}
