/// 把选中的几条对话拼成一段能贴出去的文本。
///
/// 主人要的是「把问题报给我」：他要能一次勾走几条上下文，粘过来我就能看明白
/// 谁说了什么、什么时候说的。所以每条都带时间和说话人，空消息不留空行。
library;

/// 一条要复制的消息：角色、正文、时间。
typedef TranscriptLine = ({String role, String content, DateTime at});

/// 说话人怎么称呼。他自己叫「大肥鱼」，他叫「主人」。
String speakerOf(String role) {
  switch (role) {
    case 'user':
      return '主人';
    case 'assistant':
      return 'Moss';
    default:
      return role;
  }
}

/// `15:07`；不是今天的就带上月日。
String _stamp(DateTime at, DateTime now) {
  final String hm =
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  final bool today =
      at.year == now.year && at.month == now.month && at.day == now.day;
  return today ? hm : '${at.month}-${at.day} $hm';
}

/// 拼成纯文本。空正文的行直接跳过——复制一段空白出去没有意义。
String formatTranscript(
  List<TranscriptLine> lines, {
  DateTime? now,
  bool withImages = true,
}) {
  final DateTime clock = now ?? DateTime.now();
  final buffer = StringBuffer();
  for (final line in lines) {
    final String text = line.content.trim();
    if (text.isEmpty) continue;
    if (buffer.isNotEmpty) buffer.writeln();
    buffer.writeln('[${_stamp(line.at, clock)}] ${speakerOf(line.role)}：$text');
  }
  return buffer.toString().trimRight();
}
