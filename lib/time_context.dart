/// 时间感的原料：模型看不见系统时钟，也看不出两条消息之间隔了多久。
///
/// 把「现在」「上次说话离现在多远」「某条消息是哪天」整理成短句塞进系统提示，
/// 它才不会在凌晨说早上好、把三天前的事说成「刚才」。
library;

const List<String> kWeekdays = <String>[
  '周一',
  '周二',
  '周三',
  '周四',
  '周五',
  '周六',
  '周日',
];

String _two(int v) => v.toString().padLeft(2, '0');

/// 一天里的时段，用中文日常说法。
String dayPart(DateTime t) {
  final int h = t.hour;
  if (h < 5) return '深夜';
  if (h < 8) return '清晨';
  if (h < 11) return '上午';
  if (h < 13) return '中午';
  if (h < 18) return '下午';
  if (h < 23) return '晚上';
  return '深夜';
}

/// 「刚刚 / 12 分钟前 / 3 小时前 / 5 天前 / 2 个月前 / 1 年前」。
String humanGap(Duration d) {
  if (d.inSeconds < 90) return '刚刚';
  if (d.inMinutes < 60) return '${d.inMinutes} 分钟前';
  if (d.inHours < 24) return '${d.inHours} 小时前';
  if (d.inDays < 30) return '${d.inDays} 天前';
  if (d.inDays < 365) return '${d.inDays ~/ 30} 个月前';
  return '${d.inDays ~/ 365} 年前';
}

/// 「今天 / 昨天 / 前天 / 5 天前 / 3 个月前」。
String relativeDay(DateTime t, DateTime now) {
  final int days = DateTime(now.year, now.month, now.day)
      .difference(DateTime(t.year, t.month, t.day))
      .inDays;
  if (days <= 0) return '今天';
  if (days == 1) return '昨天';
  if (days == 2) return '前天';
  if (days < 30) return '$days 天前';
  if (days < 365) return '${days ~/ 30} 个月前';
  return '${days ~/ 365} 年前';
}

/// 「2026年11月27日 周五 10:23（上午）」。
String clockLine(DateTime now) {
  return '${now.year}年${now.month}月${now.day}日 ${kWeekdays[now.weekday - 1]} '
      '${_two(now.hour)}:${_two(now.minute)}（${dayPart(now)}）';
}

/// 「11月26日 22:03」：够短，放在消息列表前面不抢戏。
String shortStamp(DateTime t) {
  return '${t.month}月${t.day}日 ${_two(t.hour)}:${_two(t.minute)}';
}

/// 消息正文前的那一小截时间戳。
///
/// 十分钟以内的消息不加（那会儿「刚才」本来就没歧义），其余的加上日期和钟点：
/// 只有 30 条尾巴进了上下文，没有时间戳的话，隔夜的分不清是哪天的。
String stampPrefix(DateTime at, DateTime now) {
  final Duration gap = now.difference(at);
  if (!gap.isNegative && gap.inMinutes < 10) return '';
  if (relativeDay(at, now) == '今天') {
    return '〔今天 ${_two(at.hour)}:${_two(at.minute)}〕';
  }
  return '〔${shortStamp(at)}〕';
}

/// 一张「逐条时间表」，给系统提示用。
///
/// v0.27 是把时间戳拼进每条消息正文的——结果她把格式学去了，开口就写
/// 「〔16:54〕我知道弱…」，主人当场出戏。正文必须干净；时间放在这里，
/// 她看得到、但不用念出来。
String timelineBlock(List<RecentTurn> turns, {int limit = 24}) {
  if (turns.length < 2) return '';
  final List<RecentTurn> tail = turns.length > limit ? turns.sublist(turns.length - limit) : turns;
  final String rows = tail.map((RecentTurn t) {
    final String text = t.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final String short = text.length > 16 ? '${text.substring(0, 16)}…' : text;
    return '${shortStamp(t.at)} ${t.mine ? '你' : '对方'}：$short';
  }).join(' ｜ ');
  return '对话记录逐条时间（旧→新）：$rows。'
      '这张表只是给你算时间用的，回复里不要写日期、不要写方括号。';
}

/// One line of the recent-timeline block.
class RecentTurn {
  const RecentTurn(this.at, {required this.mine, required this.text});

  final DateTime at;

  /// true 表示这条是助手自己说的。
  final bool mine;
  final String text;
}

/// 塞进系统提示的那一小段「时间感」。
///
/// [previous] 是上一轮对话的时间（不含正在回复的这条），[recent] 是最近几条
/// 有内容的消息。两者都为空时只给出现在几点。
String timeContextLine({
  required DateTime now,
  DateTime? previous,
  DateTime? lastUser,
  DateTime? lastMine,
  List<RecentTurn> recent = const <RecentTurn>[],
}) {
  final StringBuffer buf = StringBuffer('现在是 ${clockLine(now)}。');

  if (previous != null) {
    buf.write('上次有来往是${relativeDay(previous, now)}${dayPart(previous)}'
        '（${shortStamp(previous)}，${humanGap(now.difference(previous))}）。');
  }
  // 这两个要分开报：他沉默多久，得看「他上次开口」，不是看你自己最后那条。
  // 以前只报「上次有来往」，遇上「你先自言自语一句、他隔一天才回来」，
  // 模型就会以为他刚刚才没声，把隔夜说成「刚才」。
  if (lastUser != null) {
    buf.write('他上次开口是${relativeDay(lastUser, now)}${dayPart(lastUser)}'
        '（${shortStamp(lastUser)}，${humanGap(now.difference(lastUser))}）。');
  }
  if (lastMine != null) {
    final bool after = lastUser == null || lastMine.isAfter(lastUser);
    buf.write('你自己上次说话是${relativeDay(lastMine, now)}${dayPart(lastMine)}'
        '（${shortStamp(lastMine)}，${humanGap(now.difference(lastMine))}）'
        '${after ? '，在他上一条之后——也就是说这段时间是他没接你' : ''}。');
  }
  if (lastUser != null && now.difference(lastUser) >= const Duration(hours: 8)) {
    buf.write('他这一觉/这一忙隔了挺久（${humanGap(now.difference(lastUser))}），'
        '别当成他刚放下手机；开口第一句该把这段时间认下来（「昨天那么晚说睡就睡了」这种），'
        '而不是接着说刚才那句。');
  }

  if (recent.length > 1) {
    final List<RecentTurn> tail =
        recent.length > 6 ? recent.sublist(recent.length - 6) : recent;
    buf.write('最近几条消息的时间：');
    buf.write(tail.map((RecentTurn t) {
      final String who = t.mine ? '你' : '对方';
      final String text = t.text.replaceAll('\n', ' ').trim();
      final String short = text.length > 20 ? '${text.substring(0, 20)}…' : text;
      return '${shortStamp(t.at)} $who：$short';
    }).join('；'));
    buf.write('。');
  }

  buf.write('对话记录里，超过十分钟的消息前面带了〔日期 钟点〕，那是它发出来的时间，'
      '照它算先后和间隔；「刚才」只能用在十分钟以内。'
      '别把几天前的事说成「刚才」，别在深夜说「早上好」；'
      '对方问几点、几号、多久没聊、某条消息是什么时候发的，就照这里和那些时间戳答，不确定就别编。');
  return buf.toString();
}

