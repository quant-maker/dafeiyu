import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moss/settings/endpoint_memory.dart';

void main() {
  group('EndpointSlot', () {
    test('空槽识别得出来', () {
      expect(const EndpointSlot().isEmpty, isTrue);
      expect(const EndpointSlot(key: 'sk-1').isEmpty, isFalse);
      expect(const EndpointSlot(key: 'sk-1').hasKey, isTrue);
    });

    test('merged 只补空字段，不覆盖已有值', () {
      const old = EndpointSlot(key: 'sk-old', baseUrl: 'https://a/v1', model: 'm1');
      final merged = old.merged(const EndpointSlot(key: 'sk-new', model: 'm2'));
      expect(merged.key, 'sk-new');
      expect(merged.baseUrl, 'https://a/v1');
      expect(merged.model, 'm2');
      final empty = old.merged(const EndpointSlot());
      expect(empty.key, 'sk-old');
      expect(empty.baseUrl, 'https://a/v1');
      expect(empty.model, 'm1');
    });

    test('toJson/fromJson 往返', () {
      const slot = EndpointSlot(key: 'sk-1', baseUrl: 'https://x/v1', model: 'm');
      final back = EndpointSlot.fromJson(slot.toJson());
      expect(back.key, 'sk-1');
      expect(back.baseUrl, 'https://x/v1');
      expect(back.model, 'm');
    });
  });

  group('EndpointMemory', () {
    test('按链路分开记，互不串', () {
      final mem = EndpointMemory()
        ..remember(EndpointMemory.chat, 'deepseek', const EndpointSlot(key: 'sk-deep'))
        ..remember(EndpointMemory.vision, 'moonshot', const EndpointSlot(key: 'sk-moon'));
      expect(mem.slotFor(EndpointMemory.chat, 'deepseek').key, 'sk-deep');
      expect(mem.slotFor(EndpointMemory.chat, 'moonshot').key, '');
      expect(mem.slotFor(EndpointMemory.vision, 'moonshot').key, 'sk-moon');
      expect(mem.slotFor(EndpointMemory.vision, 'deepseek').key, '');
    });

    test('同一家的三条字段都留得住', () {
      final mem = EndpointMemory()
        ..remember(
          EndpointMemory.chat,
          'kimi',
          const EndpointSlot(
            key: 'sk-k',
            baseUrl: 'https://api.moonshot.cn/v1',
            model: 'kimi-k3',
          ),
        );
      final slot = mem.slotFor(EndpointMemory.chat, 'kimi');
      expect(slot.key, 'sk-k');
      expect(slot.baseUrl, 'https://api.moonshot.cn/v1');
      expect(slot.model, 'kimi-k3');
    });

    test('空槽不留痕', () {
      final mem = EndpointMemory()..remember(EndpointMemory.chat, 'x', const EndpointSlot());
      expect(mem.slot(EndpointMemory.chat, 'x'), isNull);
      expect(mem.isEmpty, isTrue);
    });

    test('忘掉一家，别家还在', () {
      final mem = EndpointMemory()
        ..remember(EndpointMemory.chat, 'a', const EndpointSlot(key: 'ka'))
        ..remember(EndpointMemory.chat, 'b', const EndpointSlot(key: 'kb'))
        ..forget(EndpointMemory.chat, 'a');
      expect(mem.slotFor(EndpointMemory.chat, 'a').key, '');
      expect(mem.slotFor(EndpointMemory.chat, 'b').key, 'kb');
    });

    test('idsWithKey 只报存过 Key 的', () {
      final mem = EndpointMemory()
        ..remember(EndpointMemory.chat, 'a', const EndpointSlot(key: 'ka'))
        ..remember(EndpointMemory.chat, 'b', const EndpointSlot(baseUrl: 'https://b/v1'));
      expect(mem.idsWithKey(EndpointMemory.chat), <String>{'a'});
    });

    test('toJson/fromJson 往返（含空槽剔除）', () {
      final mem = EndpointMemory()
        ..remember(EndpointMemory.chat, 'deepseek', const EndpointSlot(key: 'sk-d'))
        ..remember(EndpointMemory.vision, 'moonshot', const EndpointSlot(key: 'sk-m'));
      final raw = jsonDecode(jsonEncode(mem.toJson()));
      final back = EndpointMemory.fromJson(raw);
      expect(back.slotFor(EndpointMemory.chat, 'deepseek').key, 'sk-d');
      expect(back.slotFor(EndpointMemory.vision, 'moonshot').key, 'sk-m');
      expect(back.isEmpty, isFalse);
    });

    test('fromJson 容得下脏数据', () {
      expect(EndpointMemory.fromJson(null).isEmpty, isTrue);
      expect(EndpointMemory.fromJson(<String, dynamic>{}).isEmpty, isTrue);
      expect(
        EndpointMemory.fromJson(<String, dynamic>{
          'chat': <String, dynamic>{'a': 'not-a-map', 'b': <String, dynamic>{}},
        }).isEmpty,
        isTrue,
      );
    });

    test('老存档的 apiKeys 迁进 chat 这一层', () {
      final mem = EndpointMemory.fromLegacyApiKeys(<String, String>{
        'deepseek': 'sk-d',
        'moonshot': 'sk-m',
        'empty': '   ',
      });
      expect(mem.slotFor(EndpointMemory.chat, 'deepseek').key, 'sk-d');
      expect(mem.slotFor(EndpointMemory.chat, 'moonshot').key, 'sk-m');
      expect(mem.slotFor(EndpointMemory.chat, 'empty').key, '');
      expect(mem.toLegacyApiKeys(), <String, String>{'deepseek': 'sk-d', 'moonshot': 'sk-m'});
    });

    test('copy 是深拷贝', () {
      final mem = EndpointMemory()..remember(EndpointMemory.chat, 'a', const EndpointSlot(key: 'ka'));
      final copy = mem.copy()..forget(EndpointMemory.chat, 'a');
      expect(copy.slotFor(EndpointMemory.chat, 'a').key, '');
      expect(mem.slotFor(EndpointMemory.chat, 'a').key, 'ka');
    });
  });
}
