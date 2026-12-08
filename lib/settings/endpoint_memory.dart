/// 按「接口 + 厂商」记住上次填过的三件套：API Key、Base URL、模型名。
///
/// 为什么需要它：一个 Key 只对得上一家。以前换厂商回来只剩最后一个 Key，
/// 于是每次切换都要重新粘贴。聊天接口从一开始就有一份内存里的 `_keys`，
/// 但它只在同一次打开设置里有效，而且看图 / 视频 / 语音识别那几条链路
/// 连内存都没有——换一次厂商就得重填一次。
///
/// 这里只做一件很窄的事：一份能存进 SharedPreferences 的小账本。
/// 不碰网络、不碰 UI，方便单测。
library;

/// 一条链路在某家厂商下用过的东西。
class EndpointSlot {
  const EndpointSlot({this.key = '', this.baseUrl = '', this.model = ''});

  final String key;
  final String baseUrl;
  final String model;

  bool get isEmpty => key.isEmpty && baseUrl.isEmpty && model.isEmpty;
  bool get hasKey => key.isNotEmpty;

  EndpointSlot copyWith({String? key, String? baseUrl, String? model}) {
    return EndpointSlot(
      key: key ?? this.key,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
    );
  }

  /// 把 [other] 里非空的字段盖上来（空字符串视为「没改」）。
  EndpointSlot merged(EndpointSlot other) {
    return EndpointSlot(
      key: other.key.isNotEmpty ? other.key : key,
      baseUrl: other.baseUrl.isNotEmpty ? other.baseUrl : baseUrl,
      model: other.model.isNotEmpty ? other.model : model,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'baseUrl': baseUrl,
        'model': model,
      };

  factory EndpointSlot.fromJson(Map<String, dynamic> j) => EndpointSlot(
        key: (j['key'] ?? '') as String? ?? '',
        baseUrl: (j['baseUrl'] ?? '') as String? ?? '',
        model: (j['model'] ?? '') as String? ?? '',
      );

  @override
  String toString() =>
      'EndpointSlot(key: ${key.isEmpty ? '-' : '***'}, baseUrl: $baseUrl, model: $model)';
}

/// 一本小账本：`scope -> id -> slot`。
///
/// scope 是链路的名字（[chat] / [vision] / [video] / [asr]），id 是厂商或预设
/// 的 id（`deepseek`、`moonshot`、`local`…）。
class EndpointMemory {
  EndpointMemory([Map<String, Map<String, EndpointSlot>>? scopes])
      : _scopes = <String, Map<String, EndpointSlot>>{
          for (final e in (scopes ?? const <String, Map<String, EndpointSlot>>{}).entries)
            e.key: Map<String, EndpointSlot>.of(e.value),
        };

  /// 聊天模型那一路。
  static const String chat = 'chat';

  /// 看图（多模态）那一路。
  static const String vision = 'vision';

  /// 视频逐帧识别那一路。
  static const String video = 'video';

  /// 语音识别（转写）那一路。
  static const String asr = 'asr';

  final Map<String, Map<String, EndpointSlot>> _scopes;

  /// 只用于没有「厂商」可言的链路（视频目前只有一个槽）。
  static const String defaultId = 'default';

  EndpointSlot? slot(String scope, String id) => _scopes[scope]?[id];

  /// 记下一家。空槽不留痕（免得账本被空记录撑大）。
  void remember(String scope, String id, EndpointSlot slot) {
    if (id.isEmpty) return;
    final bucket = _scopes.putIfAbsent(scope, () => <String, EndpointSlot>{});
    if (slot.isEmpty) {
      bucket.remove(id);
      return;
    }
    bucket[id] = slot;
  }

  /// 只补字段，不覆盖已有的（用于「保存时把当前这套盖上去」）。
  void merge(String scope, String id, EndpointSlot slot) {
    final old = slotFor(scope, id);
    remember(scope, id, old.merged(slot));
  }

  EndpointSlot slotFor(String scope, String id) =>
      slot(scope, id) ?? const EndpointSlot();

  void forget(String scope, String id) {
    _scopes[scope]?.remove(id);
  }

  /// 这家里存过 Key 的那些 id（给下拉菜单打标记用）。
  Set<String> idsWithKey(String scope) => <String>{
        for (final e in (_scopes[scope] ?? const <String, EndpointSlot>{}).entries)
          if (e.value.hasKey) e.key,
      };

  bool get isEmpty => _scopes.values.every((m) => m.isEmpty);

  Map<String, dynamic> toJson() => <String, dynamic>{
        for (final e in _scopes.entries)
          if (e.value.isNotEmpty)
            e.key: <String, dynamic>{
              for (final s in e.value.entries)
                if (!s.value.isEmpty) s.key: s.value.toJson(),
            },
      };

  factory EndpointMemory.fromJson(Object? raw) {
    if (raw is! Map) return EndpointMemory();
    final out = <String, Map<String, EndpointSlot>>{};
    for (final scope in raw.entries) {
      final slots = scope.value;
      if (slots is! Map) continue;
      final bucket = <String, EndpointSlot>{};
      for (final s in slots.entries) {
        if (s.value is Map) {
          final slot = EndpointSlot.fromJson(
            (s.value as Map).map((k, v) => MapEntry(k.toString(), v)),
          );
          if (!slot.isEmpty) bucket[s.key.toString()] = slot;
        }
      }
      if (bucket.isNotEmpty) out[scope.key.toString()] = bucket;
    }
    return EndpointMemory(out);
  }

  /// 老版本只存了 `apiKeys: {厂商id: key}`，读出来迁到 chat 这一层。
  factory EndpointMemory.fromLegacyApiKeys(Map<String, String> keys) {
    final mem = EndpointMemory();
    for (final e in keys.entries) {
      if (e.value.trim().isEmpty) continue;
      mem.remember(chat, e.key, EndpointSlot(key: e.value.trim()));
    }
    return mem;
  }

  /// 向下兼容：把 chat 那层的 Key 摊平成老的 `apiKeys` 形状。
  Map<String, String> toLegacyApiKeys() => <String, String>{
        for (final e in (_scopes[chat] ?? const <String, EndpointSlot>{}).entries)
          if (e.value.hasKey) e.key: e.value.key,
      };

  EndpointMemory copy() => EndpointMemory.fromJson(toJson());
}
