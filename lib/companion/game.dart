/// 她自己写的小游戏 / 小页面：存起来，点开就能玩。
///
/// 主人要的是「让她开发点小游戏和我玩」。这一层只做三件事：
/// 存一段 HTML、给它一个标题、保证它在手机屏幕上是能用的（补 viewport / 补底色）。
/// 真正的渲染在 `ui/game_view.dart`（web 用 iframe，安卓用 WebView）。
library;

import 'dart:convert';

/// 一个作品。
class Game {
  const Game({
    required this.id,
    required this.title,
    required this.html,
    required this.createdAt,
    this.note = '',
    this.revision = 1,
  });

  final String id;
  final String title;
  final String html;
  final DateTime createdAt;

  /// 她自己写的一句话说明（怎么玩、改了什么）。
  final String note;

  /// 第几版。改一次 +1——主人要能看出「还是那一件，改好了」，
  /// 而不是「怎么又冒出来一个新的」。
  final int revision;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'title': title,
        'note': note,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'revision': revision,
      };

  static Game? fromJson(Object? raw, String html) {
    if (raw is! Map) return null;
    final String title = '${raw['title'] ?? ''}'.trim();
    final int at = (raw['createdAt'] as num?)?.toInt() ?? 0;
    if (title.isEmpty || at <= 0) return null;
    final int revision = (raw['revision'] as num?)?.toInt() ?? 1;
    return Game(
      id: '${raw['id'] ?? ''}',
      title: title,
      note: '${raw['note'] ?? ''}',
      html: html,
      createdAt: DateTime.fromMillisecondsSinceEpoch(at),
      revision: revision < 1 ? 1 : revision,
    );
  }

  /// 索引里只放元数据，HTML 单独存一个键（几十 KB 不该塞进同一个 JSON）。
  static String encodeIndex(List<Game> games) =>
      jsonEncode(<Object?>[for (final Game g in games) g.toJson()]);

  /// 把模型给的片段补成能在手机上跑的一页。
  ///
  /// 她常常只写 `<canvas>` + `<script>`：没有 viewport 的话手机上会缩成一团，
  /// 没有背景色的话深色主题下字和底都是黑的。
  static String wrap(String html) {
    final String text = html.trim();
    if (RegExp(r'<html[\s>]', caseSensitive: false).hasMatch(text)) {
      return _withViewport(text);
    }
    return _withViewport('<!doctype html><html lang="zh"><head><meta charset="utf-8">'
        '<title>game</title></head><body>$text</body></html>');
  }

  static String _withViewport(String html) {
    if (RegExp(r'name="viewport"', caseSensitive: false).hasMatch(html)) return html;
    const String meta = '<meta name="viewport" content="width=device-width,initial-scale=1,'
        'maximum-scale=1,user-scalable=no">';
    final RegExpMatch? head = RegExp(r'<head[^>]*>', caseSensitive: false).firstMatch(html);
    if (head != null) {
      return html.replaceRange(head.end, head.end, meta);
    }
    final RegExpMatch? body = RegExp(r'<body[^>]*>', caseSensitive: false).firstMatch(html);
    if (body != null) {
      return html.replaceRange(body.start, body.start, '<head>$meta</head>');
    }
    return '<!doctype html><html><head>$meta</head><body>${html.replaceAll(RegExp(r'</?html[^>]*>'), '')}</body></html>';
  }

  /// 默认底色：她不写 CSS 时也得看得清。
  static const String defaultStyle = '<style>html,body{margin:0;padding:0;'
      'background:#0b1114;color:#e8f1ee;font-family:-apple-system,"PingFang SC",sans-serif;'
      'overflow:hidden}</style>';
}

/// 从模型输出里把 HTML 抠出来（它爱在前后加 ```html 和解释）。
String extractHtml(String raw) {
  final String text = raw.trim();
  final RegExpMatch? fence =
      RegExp(r'```(?:html)?\s*\n([\s\S]*?)```', caseSensitive: false).firstMatch(text);
  if (fence != null) return fence.group(1)!.trim();
  final int start = text.indexOf('<');
  final int end = text.lastIndexOf('>');
  if (start >= 0 && end > start) return text.substring(start, end + 1).trim();
  return text;
}
