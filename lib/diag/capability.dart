/// 能力路由：对话、看图、视频可以指向三个不同的服务，各自都可能不可用。
///
/// 目的不是「聪明地选一个」，而是**别在不可用的时候装没事**：图发出去、
/// 对面不认识、主人只看到一段胡话——这比明确报错难受得多。
///
/// 这里只做纯决策，不碰网络也不碰 Flutter，方便直接测。
library;

/// 上次探测的结论。
enum ProbeVerdict { unknown, sees, unsure, blind }

/// 一条服务端点（只留请求必需的三样，开关由调用方决定）。
class Endpoint {
  const Endpoint({
    required this.label,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
  });

  /// 给人看的名：对话 / 看图 / 视频。
  final String label;
  final String baseUrl;
  final String apiKey;
  final String model;

  bool get usable =>
      baseUrl.trim().isNotEmpty && apiKey.trim().isNotEmpty && model.trim().isNotEmpty;

  /// 缺什么，一句话说清楚。
  String get missing {
    final parts = <String>[
      if (baseUrl.trim().isEmpty) 'Base URL',
      if (apiKey.trim().isEmpty) 'API Key',
      if (model.trim().isEmpty) '模型名',
    ];
    return parts.isEmpty ? '（没配这个模型）' : parts.join('、');
  }

  /// 缓存键：同一个地址 + 同一个模型才算同一条链路。
  String get key => '${baseUrl.trim()}|${model.trim()}';

  @override
  String toString() => '$label($model)';
}

/// 一次发图的路由结论。
class ImagePlan {
  const ImagePlan({
    required this.chosen,
    required this.chosenVerdict,
    required this.notes,
    required this.blockedReason,
    required this.candidates,
  });

  /// 最终用哪条链路；null = 一条能用的都没有。
  final Endpoint? chosen;

  /// 这条链路上次探测的结论。
  final ProbeVerdict chosenVerdict;

  /// 给人看的提醒（上次看不见、备用链路更好之类）。
  final List<String> notes;

  /// 不能发的原因；能发就是 null。
  final String? blockedReason;

  /// 按优先级排好的可用链路（看图优先，其次对话）。
  final List<Endpoint> candidates;

  bool get canSend => chosen != null;

  /// 上次探测说看不见——发送前值得问一句。
  bool get chosenWasBlind => chosen != null && chosenVerdict == ProbeVerdict.blind;
}

/// 选一条链路发图。
///
/// 规则（刻意简单，好解释）：
/// 1. 看图模型能用就用它；不能用就用对话模型。
/// 2. 都在、但看图的「上次探测看不见」，换对话模型；反之亦然。
/// 3. 都被判看不见：仍然用第一条，但带提醒，让 UI 去问一句。
/// 4. 一条都不完整：`blockedReason` 说清缺什么。
ImagePlan planImage({
  required Endpoint? vision,
  required Endpoint chat,
  ProbeVerdict Function(Endpoint)? verdictOf,
}) {
  final lookup = verdictOf ?? (_) => ProbeVerdict.unknown;
  final candidates = <Endpoint>[
    if (vision != null && vision.usable) vision,
    if (chat.usable) chat,
  ];

  final notes = <String>[];
  if (vision != null && !vision.usable) {
    notes.add('看图模型缺 ${vision.missing}，这张图会走对话模型');
  }

  if (candidates.isEmpty) {
    final reasons = <String>[
      if (vision == null) '看图模型没开' else '看图模型缺 ${vision.missing}',
      '对话模型缺 ${chat.missing}',
    ];
    return ImagePlan(
      chosen: null,
      chosenVerdict: ProbeVerdict.unknown,
      notes: const <String>[],
      blockedReason: '这张图发不出去：${reasons.join('；')}。到设置里补上，或者把图去掉只发文字。',
      candidates: const <Endpoint>[],
    );
  }

  final picked = candidates.firstWhere(
    (e) => lookup(e) != ProbeVerdict.blind,
    orElse: () => candidates.first,
  );
  final pickedVerdict = lookup(picked);

  if (pickedVerdict == ProbeVerdict.blind) {
    final other = candidates.length > 1;
    notes.add(
      '上次探测：${picked.label}看不见图。'
      '${other ? '另一条链路也没通过探测。' : '可以到设置里配一个能看图的模型。'}',
    );
  } else if (pickedVerdict == ProbeVerdict.unsure) {
    notes.add('上次探测：${picked.label}能收到图，但读得不太准。');
  }

  for (final e in candidates) {
    if (e.key == picked.key) continue;
    if (lookup(e) == ProbeVerdict.sees && pickedVerdict != ProbeVerdict.sees) {
      notes.add('${e.label}上次是看得见的，考虑换过去。');
    }
  }

  return ImagePlan(
    chosen: picked,
    chosenVerdict: pickedVerdict,
    notes: notes,
    blockedReason: null,
    candidates: candidates,
  );
}

/// 视频（逐帧）用哪条链路。
///
/// 必须自己能配：帧率高，通常要更便宜更快的模型，不该和精修图片共用一个。
/// 没配的时候允许退到看图模型——这是「有总比没有强」，但要说出来。
class VideoPlan {
  const VideoPlan({required this.chosen, required this.blockedReason, required this.borrowed});

  final Endpoint? chosen;
  final String? blockedReason;

  /// 是不是借用了看图模型。
  final bool borrowed;

  bool get canStart => chosen != null;
}

VideoPlan planVideo({required Endpoint? video, required Endpoint? vision}) {
  if (video != null && video.usable) {
    return VideoPlan(chosen: video, blockedReason: null, borrowed: false);
  }
  if (vision != null && vision.usable) {
    return VideoPlan(chosen: vision, blockedReason: null, borrowed: true);
  }
  final why = video == null ? '视频模型没开' : '视频模型缺 ${video.missing}';
  return VideoPlan(
    chosen: null,
    blockedReason: '逐帧识别没有出口：$why，看图模型也没配。',
    borrowed: false,
  );
}
