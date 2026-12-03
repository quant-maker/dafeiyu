import 'package:feiyu/companion/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime _t(int h, [int m = 0, int day = 3]) => DateTime(2026, 12, day, h, m);

void main() {
  group('到点判定', () {
    test('一次性：不到点不响，过了就响，响过就没了', () {
      final item = ScheduleItem(
        id: 'a',
        prompt: '该起床了',
        kind: RepeatKind.once,
        at: _t(7),
      );
      expect(dueItems(<ScheduleItem>[item], _t(6, 59)), isEmpty);
      expect(dueItems(<ScheduleItem>[item], _t(7)), hasLength(1));
      final fired = markFired(item, _t(7));
      expect(fired.enabled, isFalse);
      expect(nextFire(fired, _t(7, 1)), isNull);
    });

    test('每天：今天过了就排到明天', () {
      final item = ScheduleItem(
        id: 'b',
        prompt: '喝水',
        kind: RepeatKind.daily,
        at: _t(9),
        lastFired: _t(9),
      );
      expect(nextFire(item, _t(10)), _t(9, 0, 4));
    });

    test('每周：跳到下一个同星期', () {
      // 2026-12-03 是周四
      final item = ScheduleItem(
        id: 'c',
        prompt: '复盘',
        kind: RepeatKind.weekly,
        at: _t(9),
        weekday: 5,
      );
      final next = nextFire(item, _t(10));
      expect(next!.weekday, 5);
      expect(next.isAfter(_t(10)), isTrue);
    });

    test('每隔 N 分钟：首次按 at，之后按间隔推进', () {
      final item = ScheduleItem(
        id: 'd',
        prompt: '站起来动一下',
        kind: RepeatKind.every,
        at: _t(9),
        seconds: 1800,
      );
      expect(nextFire(item, _t(8, 30)), _t(9));
      final fired = markFired(item, _t(9));
      expect(nextFire(fired, _t(9)), _t(9, 30));
    });

    test('停用的不响', () {
      final item = ScheduleItem(
        id: 'e',
        prompt: 'x',
        kind: RepeatKind.daily,
        at: _t(9),
        enabled: false,
      );
      expect(dueItems(<ScheduleItem>[item], _t(23)), isEmpty);
      expect(nextFire(item, _t(23)), isNull);
    });

    test('到点的一起排：早的在前', () {
      final a = ScheduleItem(id: 'a', prompt: 'a', kind: RepeatKind.once, at: _t(9));
      final b = ScheduleItem(id: 'b', prompt: 'b', kind: RepeatKind.once, at: _t(7));
      final due = dueItems(<ScheduleItem>[a, b], _t(10));
      expect(due.map((e) => e.id).toList(), <String>['b', 'a']);
    });
  });

  group('从工具参数建任务', () {
    test('at / daily / weekly / every_minutes 都认得', () {
      final now = _t(8);
      expect(
        buildSchedule(prompt: '叫我', args: <String, Object?>{'at': '2026-12-04T07:00:00'}, now: now)!.kind,
        RepeatKind.once,
      );
      expect(
        buildSchedule(prompt: '喝水', args: <String, Object?>{'daily': '09:30'}, now: now)!.at.hour,
        9,
      );
      final weekly = buildSchedule(
          prompt: '复盘', args: <String, Object?>{'weekly': '5 09:00'}, now: now)!;
      expect(weekly.kind, RepeatKind.weekly);
      expect(weekly.weekday, 5);
      expect(
        buildSchedule(prompt: '动一下', args: <String, Object?>{'every_minutes': 30}, now: now)!.seconds,
        1800,
      );
    });

    test('过去的时间、坏格式、空话都拒掉（她要能跟主人说清）', () {
      final now = _t(8);
      expect(buildSchedule(prompt: 'x', args: <String, Object?>{'at': '2026-12-01T07:00:00'}, now: now),
          isNull);
      expect(buildSchedule(prompt: 'x', args: <String, Object?>{'daily': '25:00'}, now: now), isNull);
      expect(buildSchedule(prompt: 'x', args: <String, Object?>{'every_minutes': 0}, now: now), isNull);
      expect(buildSchedule(prompt: '   ', args: <String, Object?>{'daily': '09:00'}, now: now), isNull);
      expect(buildSchedule(prompt: 'x', args: const <String, Object?>{}, now: now), isNull);
    });
  });

  test('存进 JSON 再读出来，字段不丢', () {
    final items = <ScheduleItem>[
      ScheduleItem(
        id: 'a',
        prompt: '叫我起床',
        kind: RepeatKind.weekly,
        at: _t(7),
        weekday: 3,
        lastFired: _t(7),
        createdAt: _t(6),
      ),
    ];
    final decoded = ScheduleItem.decodeList(ScheduleItem.encodeList(items));
    expect(decoded.single.prompt, '叫我起床');
    expect(decoded.single.kind, RepeatKind.weekly);
    expect(decoded.single.weekday, 3);
    expect(decoded.single.lastFired, _t(7));
  });

  test('坏 JSON 不炸，只是空手', () {
    expect(ScheduleItem.decodeList(''), isEmpty);
    expect(ScheduleItem.decodeList('{不是数组}'), isEmpty);
    expect(ScheduleItem.decodeList('[{"prompt":""}]'), isEmpty);
  });

  test('说给人听的写法', () {
    expect(describeSchedule(ScheduleItem(id: 'a', prompt: 'p', kind: RepeatKind.daily, at: _t(7, 5))),
        '每天 07:05');
    expect(
        describeSchedule(ScheduleItem(
            id: 'b', prompt: 'p', kind: RepeatKind.weekly, at: _t(9), weekday: 3)),
        '每周三 09:00');
    expect(
        describeSchedule(
            ScheduleItem(id: 'c', prompt: 'p', kind: RepeatKind.every, at: _t(9), seconds: 7200)),
        '每 2 小时');
  });
}
