/// 探测结论的本地缓存：测过就记住，下次发图前先看一眼。
///
/// 存在 SharedPreferences 里，跟着 App 走，不需要联网。
/// 关键取舍：**结论会过期**。模型换代、网关换实现都可能让「看不见」变成
/// 「看得见」，所以超过 [maxAge] 的结论一律当没测过，不拿旧账拦人。
library;

import 'dart:convert';

import 'capability.dart';

/// 存储抽象——真实实现是 SharedPreferences，测试里塞内存版。
abstract class ProbeStore {
  Future<Map<String, dynamic>> read();
  Future<void> write(Map<String, dynamic> data);
}

/// 一次探测记录。
class ProbeEntry {
  const ProbeEntry({required this.verdict, required this.at});

  final ProbeVerdict verdict;
  final DateTime at;

  bool freshAt(DateTime now, Duration maxAge) => now.difference(at) < maxAge;

  Map<String, dynamic> toJson() => {'v': verdict.name, 'at': at.toIso8601String()};

  static ProbeEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['v'];
    final at = DateTime.tryParse('${raw['at']}');
    if (name is! String || at == null) return null;
    for (final v in ProbeVerdict.values) {
      if (v.name == name) return ProbeEntry(verdict: v, at: at);
    }
    return null;
  }
}

/// 结论有效期：一周。模型换得太快，久了就不作数。
const Duration kProbeMaxAge = Duration(days: 7);

class ProbeCache {
  ProbeCache(this._store, {this.maxAge = kProbeMaxAge, DateTime Function()? clock, this.key = 'moss.probe.v1'})
      : _now = clock ?? DateTime.now;

  final ProbeStore _store;
  final Duration maxAge;
  final DateTime Function() _now;
  final String key;

  Map<String, ProbeEntry>? _mem;

  Future<Map<String, ProbeEntry>> _load() async {
    final cached = _mem;
    if (cached != null) return cached;
    final raw = await _store.read();
    final bucket = raw[key];
    final out = <String, ProbeEntry>{};
    if (bucket is Map) {
      bucket.forEach((k, v) {
        final e = ProbeEntry.fromJson(v);
        if (e != null) out['$k'] = e;
      });
    }
    _mem = out;
    return out;
  }

  /// 查一条链路的结论；过期或没测过都返回 unknown。
  Future<ProbeVerdict> verdictFor(String endpointKey) async {
    final all = await _load();
    final e = all[endpointKey];
    if (e == null) return ProbeVerdict.unknown;
    if (!e.freshAt(_now(), maxAge)) return ProbeVerdict.unknown;
    return e.verdict;
  }

  /// 记一次探测（测试页点完就调这个）。
  Future<void> record(String endpointKey, ProbeVerdict verdict) async {
    final all = await _load();
    all[endpointKey] = ProbeEntry(verdict: verdict, at: _now());
    final raw = await _store.read();
    raw[key] = all.map((k, v) => MapEntry(k, v.toJson()));
    await _store.write(raw);
  }

  /// 扔掉内存里的副本，下次查询重新读盘。
  ///
  /// 设置页测完会写盘，但聊天页手里的 [ProbeCache] 还留着旧结论——
  /// 从设置页回来必须清一次，否则刚测出的「看不见」不生效。
  void invalidate() {
    _mem = null;
  }

  /// 清空（设置页「忘记这些结论」用）。
  Future<void> clear() async {
    _mem = <String, ProbeEntry>{};
    final raw = await _store.read();
    raw.remove(key);
    await _store.write(raw);
  }

  /// 把结论转成 [planImage] 需要的同步查表函数；未命中就当没测过。
  Future<ProbeVerdict Function(Endpoint)> lookup() async {
    final all = await _load();
    final now = _now();
    return (Endpoint e) {
      final entry = all[e.key];
      if (entry == null || !entry.freshAt(now, maxAge)) return ProbeVerdict.unknown;
      return entry.verdict;
    };
  }
}

/// 内存版存储，测试用。
class MemoryProbeStore implements ProbeStore {
  MemoryProbeStore([Map<String, dynamic>? seed]) : _data = seed ?? <String, dynamic>{};

  Map<String, dynamic> _data;

  @override
  Future<Map<String, dynamic>> read() async => Map<String, dynamic>.from(_data);

  @override
  Future<void> write(Map<String, dynamic> data) async {
    _data = Map<String, dynamic>.from(data);
  }

  String debugJson() => jsonEncode(_data);
}
