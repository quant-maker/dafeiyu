/// 他自己记的定时任务：到点往聊天里说一句。
///
/// 这一层只做「什么时候该响」和「怎么存在一句话里」两件事，不碰界面也不碰模型，
/// 好测。真正的投递在 main.dart 里：到点把 [ScheduleItem.prompt] 作为他的话写进
/// 对话，并把 lastFired 推到下一个时刻。
///
/// 老实说清楚的能力边界：他只在 App 活着的时候会响。手机把 App 杀了，
/// 这条不会自己醒来——补发发生在下次打开 App 的时候。
library;

import 'dart:convert';

/// 重复方式。
enum RepeatKind {
  once,
  daily,
  weekly,
  every;

  static RepeatKind fromId(String id) {
    for (final RepeatKind k in RepeatKind.values) {
      if (k.name == id) return k;
    }
    return RepeatKind.once;
  }
}

/// 一条定时任务。
class ScheduleItem {
  const ScheduleItem({
    required this.id,
    required this.prompt,
    required this.kind,
    required this.at,
    this.weekday = 1,
    this.seconds = 0,
    this.lastFired,
    this.enabled = true,
    this.createdAt,
  });

  final String id;

  /// 到点要说的那句话（他自己写，直接投递）。
  final String prompt;
  final RepeatKind kind;

  /// once / daily / weekly 用这个字段（当天的 HH:mm 已折算进去）。
  final DateTime at;

  /// weekly：ISO 星期（1=周一 … 7=周日）。
  final int weekday;

  /// every：间隔秒数（下限 60）。
  final int seconds;

  final DateTime? lastFired;
  final bool enabled;
  final DateTime? createdAt;

  ScheduleItem copyWith({DateTime? lastFired, bool? enabled, String? prompt}) => ScheduleItem(
        id: id,
        prompt: prompt ?? this.prompt,
        kind: kind,
        at: at,
        weekday: weekday,
        seconds: seconds,
        lastFired: lastFired ?? this.lastFired,
        enabled: enabled ?? this.enabled,
        createdAt: createdAt,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'prompt': prompt,
        'kind': kind.name,
        'at': at.millisecondsSinceEpoch,
        'weekday': weekday,
        'seconds': seconds,
        'lastFired': lastFired?.millisecondsSinceEpoch,
        'enabled': enabled,
        'createdAt': createdAt?.millisecondsSinceEpoch,
      };

  static ScheduleItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final String prompt = '${raw['prompt'] ?? ''}'.trim();
    final int atMillis = (raw['at'] as num?)?.toInt() ?? 0;
    if (prompt.isEmpty || atMillis <= 0) return null;
    return ScheduleItem(
      id: '${raw['id'] ?? ''}',
      prompt: prompt,
      kind: RepeatKind.fromId('${raw['kind'] ?? 'once'}'),
      at: DateTime.fromMillisecondsSinceEpoch(atMillis),
      weekday: ((raw['weekday'] as num?)?.toInt() ?? 1).clamp(1, 7),
      seconds: ((raw['seconds'] as num?)?.toInt() ?? 0).clamp(0, 86400 * 7),
      lastFired: (raw['lastFired'] as num?) == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch((raw['lastFired'] as num).toInt()),
      enabled: raw['enabled'] as bool? ?? true,
      createdAt: (raw['createdAt'] as num?) == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch((raw['createdAt'] as num).toInt()),
    );
  }

  static String encodeList(List<ScheduleItem> items) =>
      jsonEncode(<Object?>[for (final ScheduleItem item in items) item.toJson()]);

  static List<ScheduleItem> decodeList(String raw) {
    if (raw.trim().isEmpty) return const <ScheduleItem>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return const <ScheduleItem>[];
      return <ScheduleItem>[
        for (final Object? row in decoded)
          if (ScheduleItem.fromJson(row) != null) ScheduleItem.fromJson(row)!,
      ];
    } catch (_) {
      return const <ScheduleItem>[];
    }
  }
}

/// 下一次该响的时刻（严格晚于 [from]）。
DateTime? nextFire(ScheduleItem item, DateTime from) {
  if (!item.enabled) return null;
  final DateTime mark = item.lastFired ?? DateTime.fromMillisecondsSinceEpoch(0);
  final DateTime after = mark.isAfter(from) ? mark : from;
  switch (item.kind) {
    case RepeatKind.once:
      // 一次性：没响过就到点响，响过就没了
      if (item.lastFired != null) return null;
      return item.at;
    case RepeatKind.every:
      final int gap = item.seconds < 60 ? 60 : item.seconds;
      final DateTime base = item.lastFired ?? item.at;
      if (item.lastFired == null && item.at.isAfter(after)) return item.at;
      return base.add(Duration(seconds: gap));
    case RepeatKind.daily:
      DateTime next = DateTime(after.year, after.month, after.day, item.at.hour, item.at.minute);
      if (!next.isAfter(after)) next = next.add(const Duration(days: 1));
      return next;
    case RepeatKind.weekly:
      DateTime next = DateTime(after.year, after.month, after.day, item.at.hour, item.at.minute);
      while (next.weekday != item.weekday || !next.isAfter(after)) {
        next = next.add(const Duration(days: 1));
      }
      return next;
  }
}

/// 到点的那些（按时间排好），[now] 之后不会再响的（一次性且已过、已响）不进。
List<ScheduleItem> dueItems(List<ScheduleItem> items, DateTime now) {
  final due = <ScheduleItem>[];
  for (final ScheduleItem item in items) {
    if (!item.enabled) continue;
    final DateTime? next = nextFire(item, item.lastFired ?? DateTime.fromMillisecondsSinceEpoch(0));
    if (next == null) continue;
    if (!next.isAfter(now)) due.add(item);
  }
  due.sort((a, b) {
    final DateTime? na = nextFire(a, a.lastFired ?? DateTime.fromMillisecondsSinceEpoch(0));
    final DateTime? nb = nextFire(b, b.lastFired ?? DateTime.fromMillisecondsSinceEpoch(0));
    return (na ?? now).compareTo(nb ?? now);
  });
  return due;
}

/// 响过之后推进状态：一次性直接停用，其余把 lastFired 记成这次该响的时刻。
ScheduleItem markFired(ScheduleItem item, DateTime now) {
  if (item.kind == RepeatKind.once) {
    return item.copyWith(lastFired: now, enabled: false);
  }
  final DateTime? next = nextFire(item, item.lastFired ?? DateTime.fromMillisecondsSinceEpoch(0));
  return item.copyWith(lastFired: next ?? now);
}

/// 人类读法，用来回话和列清单。
String describeSchedule(ScheduleItem item) {
  String hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  const List<String> names = <String>['', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  switch (item.kind) {
    case RepeatKind.once:
      return '${item.at.month} 月 ${item.at.day} 日 ${hhmm(item.at)}（只一次）';
    case RepeatKind.daily:
      return '每天 ${hhmm(item.at)}';
    case RepeatKind.weekly:
      return '每${names[item.weekday.clamp(1, 7)]} ${hhmm(item.at)}';
    case RepeatKind.every:
      final int s = item.seconds < 60 ? 60 : item.seconds;
      if (s % 3600 == 0) return '每 ${s ~/ 3600} 小时';
      if (s % 60 == 0) return '每 ${s ~/ 60} 分钟';
      return '每 $s 秒';
  }
}

/// 他调 `schedule_create` 时把参数折成一条任务。
///
/// 返回 null 表示参数不成立（时间已经过去、周期太短），他要据此回主人一句实话。
ScheduleItem? buildSchedule({
  required String prompt,
  required Map<String, Object?> args,
  required DateTime now,
  String? id,
}) {
  final String text = prompt.trim();
  if (text.isEmpty) return null;
  final String rawId = id ?? 's${now.microsecondsSinceEpoch}';
  if (args['at'] != null) {
    final DateTime? at = DateTime.tryParse('${args['at']}'.trim());
    if (at == null || !at.isAfter(now)) return null;
    return ScheduleItem(id: rawId, prompt: text, kind: RepeatKind.once, at: at, createdAt: now);
  }
  if (args['daily'] != null) {
    final (int h, int m)? hm = parseHhmm('${args['daily']}');
    if (hm == null) return null;
    return ScheduleItem(
      id: rawId,
      prompt: text,
      kind: RepeatKind.daily,
      at: DateTime(now.year, now.month, now.day, hm.$1, hm.$2),
      createdAt: now,
    );
  }
  if (args['weekly'] != null) {
    final String raw = '${args['weekly']}'.trim();
    final RegExpMatch? m = RegExp(r'^([1-7])\s*[,\s]\s*(\d{1,2}:\d{2})$').firstMatch(raw);
    final (int h, int mm)? hm = parseHhmm(m?.group(2) ?? raw.split(RegExp(r'\s+')).last);
    final int weekday = m == null ? 1 : int.parse(m.group(1)!);
    if (hm == null) return null;
    return ScheduleItem(
      id: rawId,
      prompt: text,
      kind: RepeatKind.weekly,
      at: DateTime(now.year, now.month, now.day, hm.$1, hm.$2),
      weekday: weekday,
      createdAt: now,
    );
  }
  if (args['every_minutes'] != null) {
    final num? mins = args['every_minutes'] is num
        ? args['every_minutes'] as num
        : num.tryParse('${args['every_minutes']}');
    if (mins == null) return null;
    final int seconds = (mins * 60).round();
    if (seconds < 60) return null;
    return ScheduleItem(
      id: rawId,
      prompt: text,
      kind: RepeatKind.every,
      at: now.add(Duration(seconds: seconds)),
      seconds: seconds,
      createdAt: now,
    );
  }
  return null;
}

(int, int)? parseHhmm(String raw) {
  final RegExpMatch? m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
  if (m == null) return null;
  final int h = int.parse(m.group(1)!);
  final int min = int.parse(m.group(2)!);
  if (h < 0 || h > 23 || min < 0 || min > 59) return null;
  return (h, min);
}
