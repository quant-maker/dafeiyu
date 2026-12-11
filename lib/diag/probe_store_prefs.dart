/// SharedPreferences 版的探测结论存储。
///
/// 单独一个文件，是为了让 [ProbeCache] 的测试不拖上 Flutter 插件。
library;

import 'dart:convert';

import '../settings/kv_store.dart';

import 'probe_cache.dart';

class PrefsProbeStore implements ProbeStore {
  static const String _k = 'moss.probe.store.v1';

  @override
  Future<Map<String, dynamic>> read() async {
    final raw = await KvStore.getString(_k);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return decoded.map((k, v) => MapEntry('$k', v));
      return <String, dynamic>{};
    } catch (_) {
      // 存坏了就当没存过，别让探测记录把 App 弄崩。
      return <String, dynamic>{};
    }
  }

  @override
  Future<void> write(Map<String, dynamic> data) async {
    await KvStore.setString(_k, jsonEncode(data));
  }
}
