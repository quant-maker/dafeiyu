/// 她在干嘛——这件事得让人看得见。
///
/// 主人原话：「那我先把短剧这条线仔细理一理」之后就没声了，
/// 我看不出她是在整理，还是已经挂了。以前 AppBar 里只有一行小字
/// 「正在想…」，既不说做什么，也不说多久，更没法停。
///
/// 这里只做一件事：把「阶段 + 已经过了多久」翻成一句人话，
/// 到了不正常的时长就明说可以停，别让人干等。
library;

/// 这一轮她处在哪一步。
enum TurnPhase {
  /// 等模型的第一个字。
  thinking,

  /// 在搜（能带上关键词）。
  searching,

  /// 在读某个网页。
  reading,

  /// 叫电脑上的 DSH 干活。
  computer,

  /// 正在往外写字。
  writing,
}

/// 一句话状态 + 是不是该提醒「可能卡了」。
class TurnStatus {
  const TurnStatus({required this.text, required this.stuck});

  final String text;

  /// 时长已经不正常：界面可以给个显眼的「停」。
  final bool stuck;

  @override
  String toString() => text;
}

/// 把阶段和时长翻成状态行。
///
/// - 3 秒内不报秒数（报了就慌）
/// - 3~24 秒带上秒数
/// - 25 秒起说「还在跑」
/// - 60 秒起直接说这么久不正常、可以停
TurnStatus turnStatus({
  required TurnPhase phase,
  required Duration elapsed,
  String detail = '',
}) {
  final int secs = elapsed.inSeconds;
  final String label = _label(phase, detail);

  if (secs < 3) return TurnStatus(text: '$label…', stuck: false);
  if (secs < 25) return TurnStatus(text: '$label…（$secs 秒）', stuck: false);
  if (secs < 60) return TurnStatus(text: '$label…（$secs 秒，还在跑）', stuck: false);
  return TurnStatus(text: '$label…（$secs 秒，这么久不正常，可以停）', stuck: true);
}

String _label(TurnPhase phase, String detail) {
  final String d = detail.trim();
  switch (phase) {
    case TurnPhase.thinking:
      return d.isEmpty ? '正在想' : '正在想「$d」';
    case TurnPhase.searching:
      return d.isEmpty ? '正在搜' : '正在搜「$d」';
    case TurnPhase.reading:
      return d.isEmpty ? '正在读网页' : '正在读${d.startsWith('http') ? '网页' : '「$d」'}';
    case TurnPhase.computer:
      return d.isEmpty ? '正在让电脑干活' : '正在让电脑：$d';
    case TurnPhase.writing:
      return '正在写';
  }
}

/// 工具名 → 阶段（工具是她的动作，别让人看见 `web_fetch` 这种词）。
TurnPhase phaseForTool(String tool) {
  switch (tool) {
    case 'search_web':
      return TurnPhase.searching;
    case 'fetch_url':
      return TurnPhase.reading;
    case 'dsh_task':
      return TurnPhase.computer;
    default:
      return TurnPhase.thinking;
  }
}

/// 老代码里 `_activity` 存的是整句（「正在搜：短剧…」「电脑上：跑测试…」）。
/// 直接塞进状态行会变成「正在想「正在搜：短剧」」——这里把它拆成阶段 + 细节。
({TurnPhase phase, String detail}) parseActivity(String raw) {
  final String t = raw.trim();
  if (t.isEmpty) return (phase: TurnPhase.thinking, detail: '');

  String cut(String prefix) => t.substring(prefix.length).trim();

  if (t.startsWith('正在搜：')) {
    return (phase: TurnPhase.searching, detail: _tidy(cut('正在搜：')));
  }
  if (t.startsWith('正在搜')) {
    return (phase: TurnPhase.searching, detail: _tidy(cut('正在搜')));
  }
  if (t.startsWith('正在读') || t.startsWith('正在翻')) {
    return (phase: TurnPhase.reading, detail: '');
  }
  if (t.startsWith('正在叫电脑') || t.startsWith('叫电脑')) {
    return (phase: TurnPhase.computer, detail: '');
  }
  if (t.startsWith('电脑上：')) {
    return (phase: TurnPhase.computer, detail: _tidy(cut('电脑上：')));
  }
  if (t.startsWith('电脑上')) {
    return (phase: TurnPhase.computer, detail: _tidy(cut('电脑上')));
  }
  if (t.startsWith('正在看图') || t.startsWith('正在上传图片')) {
    return (phase: TurnPhase.thinking, detail: '看图');
  }
  if (t.startsWith('正在写')) {
    return (phase: TurnPhase.writing, detail: '');
  }
  // 兜底：去掉「正在」和末尾省略号，剩下的当关键词。
  String d = t;
  if (d.startsWith('正在')) d = d.substring(2);
  if (d.contains('：')) d = d.split('：').last;
  return (phase: TurnPhase.thinking, detail: _tidy(d));
}

String _tidy(String s) {
  String t = s.trim();
  while (t.endsWith('…') || t.endsWith('...') || t.endsWith('。')) {
    t = t.substring(0, t.length - (t.endsWith('...') ? 3 : 1)).trim();
  }
  return t;
}
