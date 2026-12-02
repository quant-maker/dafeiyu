import 'package:feiyu/time_context.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dayPart speaks the way people do', () {
    expect(dayPart(DateTime(2026, 11, 27, 3)), '深夜');
    expect(dayPart(DateTime(2026, 11, 27, 6)), '清晨');
    expect(dayPart(DateTime(2026, 11, 27, 9)), '上午');
    expect(dayPart(DateTime(2026, 11, 27, 12)), '中午');
    expect(dayPart(DateTime(2026, 11, 27, 15)), '下午');
    expect(dayPart(DateTime(2026, 11, 27, 20)), '晚上');
    expect(dayPart(DateTime(2026, 11, 27, 23)), '深夜');
  });

  test('humanGap keeps the largest sensible unit', () {
    expect(humanGap(const Duration(seconds: 20)), '刚刚');
    expect(humanGap(const Duration(minutes: 40)), '40 分钟前');
    expect(humanGap(const Duration(hours: 5)), '5 小时前');
    expect(humanGap(const Duration(days: 3, hours: 4)), '3 天前');
    expect(humanGap(const Duration(days: 75)), '2 个月前');
    expect(humanGap(const Duration(days: 800)), '2 年前');
  });

  test('relativeDay names the day instead of counting from now', () {
    final DateTime now = DateTime(2026, 11, 27, 10, 23);
    expect(relativeDay(DateTime(2026, 11, 27, 1), now), '今天');
    expect(relativeDay(DateTime(2026, 11, 26, 22), now), '昨天');
    expect(relativeDay(DateTime(2026, 11, 25, 22), now), '前天');
    expect(relativeDay(DateTime(2026, 11, 22, 22), now), '5 天前');
    expect(relativeDay(DateTime(2026, 9, 1), now), '2 个月前');
  });

  test('clockLine carries the weekday and the time of day', () {
    expect(clockLine(DateTime(2026, 11, 27, 10, 5)), '2026年11月27日 周五 10:05（上午）');
  });

  test('shortStamp pads the clock', () {
    expect(shortStamp(DateTime(2026, 11, 6, 9, 7)), '11月6日 09:07');
  });

  test('the prompt block matches the clock, the gap and the last turns', () {
    final DateTime now = DateTime(2026, 11, 27, 10, 23);
    final String block = timeContextLine(
      now: now,
      previous: DateTime(2026, 11, 26, 22, 3),
      recent: <RecentTurn>[
        RecentTurn(DateTime(2026, 11, 26, 22, 0), mine: false, text: '我先睡啦'),
        RecentTurn(DateTime(2026, 11, 26, 22, 3), mine: true, text: '晚安'),
        RecentTurn(now, mine: false, text: '早'),
      ],
    );
    expect(block, startsWith('现在是 2026年11月27日 周五 10:23（上午）。'));
    expect(block, contains('上次有来往是昨天晚上（11月26日 22:03，12 小时前）。'));
    expect(block, contains('最近几条消息的时间：11月26日 22:00 对方：我先睡啦；'
        '11月26日 22:03 你：晚安；11月27日 10:23 对方：早。'));
    expect(block, contains('别在深夜说「早上好」'));
  });

  test('隔夜之后不许把 19 小时说成「刚才」：他上次开口和我的上一条分开报', () {
    // 这就是主人抓到的那个例子：昨晚 23:00 之后没人说话，今天 13:24 她自己说了一句
    // 「中午了，你吃了吗」，14:33 主人回来。以前只报「上次有来往 = 13:24（1 小时前）」，
    // 她就以为主人刚放下手机，回一句「我刚问完你就没声了」。
    final DateTime now = DateTime(2026, 12, 1, 14, 33);
    final String block = timeContextLine(
      now: now,
      previous: DateTime(2026, 12, 1, 13, 24),
      lastUser: DateTime(2026, 11, 30, 23, 0),
      lastMine: DateTime(2026, 12, 1, 13, 24),
    );
    expect(block, contains('他上次开口是昨天深夜（11月30日 23:00，15 小时前）'));
    expect(block, contains('你自己上次说话是今天下午（12月1日 13:24，1 小时前）'));
    expect(block, contains('别当成他刚放下手机'));
    expect(block, contains('「刚才」只能用在十分钟以内'));
  });

  test('我自己在他之后开口过，要标出来是我在等', () {
    final String block = timeContextLine(
      now: DateTime(2026, 12, 1, 14, 33),
      lastUser: DateTime(2026, 12, 1, 14, 20),
      lastMine: DateTime(2026, 12, 1, 14, 26),
    );
    expect(block, contains('在他上一条之后——也就是说这段时间是他没接你'));
  });

  test('消息时间戳：十分钟内不加，今天只给钟点，隔天给日期', () {
    final DateTime now = DateTime(2026, 12, 1, 14, 33);
    expect(stampPrefix(DateTime(2026, 12, 1, 14, 30), now), '');
    expect(stampPrefix(DateTime(2026, 12, 1, 13, 24), now), '〔今天 13:24〕');
    expect(stampPrefix(DateTime(2026, 11, 30, 23, 0), now), '〔11月30日 23:00〕');
  });

  test('逐条时间表放在系统提示里，正文不带戳', () {
    // v0.27 把〔16:54〕拼进了消息正文，她把这格式学去写进回复，主人当场出戏。
    final block = timelineBlock(<RecentTurn>[
      RecentTurn(DateTime(2026, 12, 1, 13, 24), mine: true, text: '中午了，你吃了吗'),
      RecentTurn(DateTime(2026, 12, 2, 16, 54), mine: false, text: '讲笑话别自己解释笑点'),
    ]);
    expect(block, contains('12月1日 13:24 你：中午了，你吃了吗'));
    expect(block, contains('12月2日 16:54 对方：讲笑话别自己解释笑点'));
    expect(block, contains('回复里不要写日期、不要写方括号'));
  });

  test('只有一条消息时不必给表', () {
    expect(
      timelineBlock(<RecentTurn>[
        RecentTurn(DateTime(2026, 12, 2, 16, 54), mine: false, text: '在吗'),
      ]),
      isEmpty,
    );
  });

  test('with no history the block only states the clock', () {
    final String block = timeContextLine(now: DateTime(2026, 11, 27, 10, 23));
    expect(block, startsWith('现在是 2026年11月27日 周五 10:23（上午）。'));
    expect(block, isNot(contains('上次说话')));
    expect(block, isNot(contains('最近几条消息')));
  });
}
