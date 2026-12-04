/// 把「她做过的作品」摆进常驻提示里。
///
/// 没有这一行，主人说「这个太难了」她不知道指的是哪一份；要改版就得猜，
/// 或者回头去翻几百行 HTML。这里只列最近几件：id、标题、一句说明、更新时间。
library;

import 'game.dart';

/// 一件作品在提示里占一行。id 必须露出来，她要拿它去 read_game / make_game。
String worksPromptLine(List<Game> games, {int limit = 5}) {
  if (games.isEmpty) return '';
  final List<Game> recent = <Game>[...games]
    ..sort((Game a, Game b) => b.createdAt.compareTo(a.createdAt));
  final StringBuffer buffer = StringBuffer('你做的作品（最近几件，cid 用来改版）：');
  var count = 0;
  for (final Game game in recent) {
    if (count >= limit) break;
    final String note = game.note.trim();
    final String ver = game.revision > 1 ? '·第${game.revision}版' : '';
    buffer.write('\n· ${game.title}（id=${game.id}$ver）'
        '${note.isEmpty ? '' : '：$note'}');
    count++;
  }
  if (count == 0) return '';
  buffer.write('\n主人说哪件不好玩，先 read_game 看现在的代码，只改他说的那部分，'
      '再用同一个 id 交回去；别新建一份。');
  return buffer.toString();
}

/// 读代码时给模型的搬运上限：太大的整段塞回去会把上下文撑爆。
const int kMaxGameReadChars = 24000;

/// 截断+提示（保留头尾，中间省略，方便她看清结构和结尾）。
String clipGameHtml(String html, {int max = kMaxGameReadChars}) {
  final String text = html.trim();
  if (text.length <= max) return text;
  const int head = 16000;
  final int tail = max - head - 80;
  if (tail <= 0) return '${text.substring(0, max)}\n…（后面还有 ${text.length - max} 字符被截断）';
  return '${text.substring(0, head)}\n\n…（中间省略 ${text.length - head - tail} 字符）…\n\n'
      '${text.substring(text.length - tail)}';
}
