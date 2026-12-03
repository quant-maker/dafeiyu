/// 聊天里的「点开玩」：她做好一个作品时，往对话里留一张能点的卡片。
///
/// 上一版只有一个入口（设置 → 她做的小玩意），主人当场找不到，她也说不清在哪。
/// 现在卡片跟着那条消息走：翻回去还能点开，不依赖她记住入口摆在哪。
library;

/// 消息以这一行开头就是卡片。格式：`[[game:g123]]接住小鱼`
const String kGameMarker = '[[game:';

/// 拼一条卡片消息。
String gameMessage(String id, String title) => '$kGameMarker$id]]$title';

/// 是不是卡片；是的话返回 (id, 标题)。
({String id, String title})? parseGameMessage(String content) {
  final String text = content.trim();
  if (!text.startsWith(kGameMarker)) return null;
  final int close = text.indexOf(']]');
  if (close < 0) return null;
  final String id = text.substring(kGameMarker.length, close);
  if (id.trim().isEmpty) return null;
  final String title = text.substring(close + 2).trim();
  return (id: id.trim(), title: title);
}
