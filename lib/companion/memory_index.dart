/// 记忆里「前几天」的那部分。
///
/// 原来常驻在 prompt 里的只有「今天早些时候的摘要」——所以她的记性等于只有一天：
/// 昨天、前天说过的事，除非她主动调 recall（还得向量模型在线），否则一概不知道。
/// 主人说「记性还那样」，就是这么来的。
///
/// 这里把最近几天的事按日期排成一小段常驻文本：**带日期**，宁可少放，也不要泛。
library;

typedef MemoryItem = ({DateTime at, String text});

/// 把最近几天的事拼成一段常驻记忆。
///
/// [maxChars] 是硬上限：记忆是给对话做背景的，不能把上下文吃掉。
String datedMemory(List<MemoryItem> items, {int maxChars = 1200, DateTime? now}) {
  if (items.isEmpty) return '';
  final DateTime today = _dayOf(now ?? DateTime.now());
  final sorted = <MemoryItem>[...items]..sort((a, b) => b.at.compareTo(a.at));
  final StringBuffer buffer = StringBuffer('前几天的事（按日子，越上面越近）：');
  var used = buffer.length;
  var lastLabel = '';
  for (final MemoryItem item in sorted) {
    final String text = item.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) continue;
    final String label = dayLabel(item.at, now: today);
    final String line = label == lastLabel ? '- $text' : '$label：$text';
    if (used + line.length + 1 > maxChars) break;
    buffer.write('\n$line');
    used += line.length + 1;
    lastLabel = label;
  }
  return used <= '前几天的事（按日子，越上面越近）：'.length ? '' : buffer.toString();
}

/// 昨天 / 前天 / 3 天前…；更早的写月日。
String dayLabel(DateTime at, {DateTime? now}) {
  final DateTime today = _dayOf(now ?? DateTime.now());
  final int days = today.difference(_dayOf(at)).inDays;
  if (days <= 0) return '今天';
  if (days == 1) return '昨天';
  if (days == 2) return '前天';
  if (days <= 7) return '$days 天前';
  return '${at.month} 月 ${at.day} 日';
}

DateTime _dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

/// 她要靠这个想起「我们聊过什么」，所以调子要像她自己写的备忘，不像日志。
String memoryRecallHint(String query) =>
    '想起关于「${query.trim()}」的事，从下面的笔记里找；没有就说没印象，别顺着话头编。';
