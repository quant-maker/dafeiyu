import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moss/diag/capability.dart';
import 'package:moss/diag/probe_cache.dart';

Endpoint ep(String label, {String base = 'https://api.example.com/v1', String key = 'k', String model = 'm'}) =>
    Endpoint(label: label, baseUrl: base, apiKey: key, model: model);

void main() {
  group('发图路由', () {
    test('看图模型能用就用它', () {
      final plan = planImage(
        vision: ep('看图模型', model: 'vl'),
        chat: ep('对话模型', model: 'chat'),
      );
      expect(plan.canSend, isTrue);
      expect(plan.chosen!.model, 'vl');
      expect(plan.chosenVerdict, ProbeVerdict.unknown);
      expect(plan.notes, isEmpty);
    });

    test('看图模型缺 Key → 退到对话模型，并说清缺什么', () {
      final plan = planImage(
        vision: ep('看图模型', key: '', model: 'vl'),
        chat: ep('对话模型', model: 'chat'),
      );
      expect(plan.chosen!.model, 'chat');
      expect(plan.notes.join(), contains('看图模型缺 API Key'));
    });

    test('看图模型没开 → 只走对话模型，不算错', () {
      final plan = planImage(vision: null, chat: ep('对话模型'));
      expect(plan.canSend, isTrue);
      expect(plan.chosen!.label, '对话模型');
    });

    test('两边都不完整 → 直接拦下，说清缺什么', () {
      final plan = planImage(
        vision: ep('看图模型', base: '', key: ''),
        chat: ep('对话模型', model: ''),
      );
      expect(plan.canSend, isFalse);
      expect(plan.blockedReason, contains('Base URL'));
      expect(plan.blockedReason, contains('模型名'));
      expect(plan.blockedReason, contains('把图去掉'));
    });

    test('看图模型被判看不见 → 换对话模型（如果它还行）', () {
      final vision = ep('看图模型', model: 'vl');
      final chat = ep('对话模型', model: 'chat');
      final plan = planImage(
        vision: vision,
        chat: chat,
        verdictOf: (e) => e.key == vision.key ? ProbeVerdict.blind : ProbeVerdict.sees,
      );
      expect(plan.chosen!.model, 'chat');
      expect(plan.chosenWasBlind, isFalse);
    });

    test('两条都被判看不见 → 仍然选第一条，但要求确认', () {
      final vision = ep('看图模型', model: 'vl');
      final chat = ep('对话模型', model: 'chat');
      final plan = planImage(
        vision: vision,
        chat: chat,
        verdictOf: (_) => ProbeVerdict.blind,
      );
      expect(plan.chosen!.model, 'vl');
      expect(plan.chosenWasBlind, isTrue);
      expect(plan.notes.join(), contains('看不见图'));
    });

    test('探测只认「看得见」才换链路，答不准不换', () {
      final vision = ep('看图模型', model: 'vl');
      final chat = ep('对话模型', model: 'chat');
      final plan = planImage(
        vision: vision,
        chat: chat,
        verdictOf: (e) => e.key == vision.key ? ProbeVerdict.unsure : ProbeVerdict.sees,
      );
      // 读不准但确实收到了图：还是用看图模型，只提一句。
      expect(plan.chosen!.model, 'vl');
      expect(plan.notes.join(), contains('读得不太准'));
    });
  });

  group('视频路由', () {
    test('配了视频模型就用它，不算借用', () {
      final plan = planVideo(video: ep('视频模型', model: 'vid'), vision: ep('看图模型', model: 'vl'));
      expect(plan.chosen!.model, 'vid');
      expect(plan.borrowed, isFalse);
    });

    test('视频没配 → 借用看图模型，但要标出来', () {
      final plan = planVideo(video: null, vision: ep('看图模型', model: 'vl'));
      expect(plan.chosen!.model, 'vl');
      expect(plan.borrowed, isTrue);
    });

    test('两个都没有 → 说清楚没出口', () {
      final plan = planVideo(video: ep('视频模型', key: ''), vision: null);
      expect(plan.canStart, isFalse);
      expect(plan.blockedReason, contains('没有出口'));
      expect(plan.blockedReason, contains('API Key'));
    });
  });

  group('探测结论缓存', () {
    test('记下来再查得到', () async {
      final cache = ProbeCache(MemoryProbeStore());
      expect(await cache.verdictFor('a|m'), ProbeVerdict.unknown);
      await cache.record('a|m', ProbeVerdict.blind);
      expect(await cache.verdictFor('a|m'), ProbeVerdict.blind);
    });

    test('过期的结论当没测过，不拿旧账拦人', () async {
      var now = DateTime.utc(2026, 12, 1);
      final store = MemoryProbeStore();
      final cache = ProbeCache(store, clock: () => now);
      await cache.record('a|m', ProbeVerdict.blind);

      now = now.add(const Duration(days: 6));
      expect(await cache.verdictFor('a|m'), ProbeVerdict.blind);

      now = now.add(const Duration(days: 2)); // 第 8 天
      expect(await cache.verdictFor('a|m'), ProbeVerdict.unknown);
    });

    test('存坏的数据不崩，当没存过', () async {
      final store = MemoryProbeStore({
        'moss.probe.v1': {
          'a|m': {'v': 'nonsense', 'at': 'not-a-date'},
          'b|m': 'garbage',
          'c|m': {'v': 'sees', 'at': '2026-12-01T00:00:00.000Z'},
        },
      });
      final cache = ProbeCache(store, clock: () => DateTime.utc(2026, 12, 2));
      expect(await cache.verdictFor('a|m'), ProbeVerdict.unknown);
      expect(await cache.verdictFor('b|m'), ProbeVerdict.unknown);
      expect(await cache.verdictFor('c|m'), ProbeVerdict.sees);
    });

    test('clear 之后一条都不剩', () async {
      final cache = ProbeCache(MemoryProbeStore());
      await cache.record('a|m', ProbeVerdict.sees);
      await cache.clear();
      expect(await cache.verdictFor('a|m'), ProbeVerdict.unknown);
    });

    test('设置页刚写的新结论，invalidate 之后聊天页马上能看到', () async {
      final store = MemoryProbeStore();
      final chatSide = ProbeCache(store); // 聊天页手里的实例
      final settingsSide = ProbeCache(store); // 设置页测完写盘

      expect(await chatSide.verdictFor('a|m'), ProbeVerdict.unknown);

      await settingsSide.record('a|m', ProbeVerdict.blind);
      // 没清内存副本之前，聊天页仍然看到旧结论（这正是要修的 bug）
      expect(await chatSide.verdictFor('a|m'), ProbeVerdict.unknown);

      chatSide.invalidate();
      expect(await chatSide.verdictFor('a|m'), ProbeVerdict.blind);
    });

    test('lookup() 给的函数能直接喂给 planImage', () async {
      final vision = ep('看图模型', model: 'vl');
      final chat = ep('对话模型', model: 'chat');
      final cache = ProbeCache(MemoryProbeStore());
      await cache.record(vision.key, ProbeVerdict.blind);
      final plan = planImage(vision: vision, chat: chat, verdictOf: await cache.lookup());
      expect(plan.chosen!.model, 'chat');
    });

    test('写入是 JSON 可序列化的（真机走 SharedPreferences）', () async {
      final store = MemoryProbeStore();
      final cache = ProbeCache(store);
      await cache.record('a|m', ProbeVerdict.unsure);
      final decoded = jsonDecode(store.debugJson()) as Map;
      final bucket = decoded['moss.probe.v1'] as Map;
      expect(bucket['a|m']['v'], 'unsure');
      expect(bucket['a|m']['at'], isA<String>());
    });
  });
}
