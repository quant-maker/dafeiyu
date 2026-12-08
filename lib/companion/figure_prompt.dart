/// 让「画一个手办/模型」真的像手办。
///
/// 主人要做初号机手办，要「越真实越好」，结果出来很丑。原因很具体：
/// 一句「做一个初号机的手办」丢给文生图，等于什么都没说——没相机、没光、
/// 没材质、没背景，模型只能给你一张概念草稿。这里把「手办摄影」那套参数补上。
///
/// 只对**实物类**请求生效（手办、模型、机甲、雕塑、产品图），
/// 画插画、画风景时不会乱加「PVC 材质、影棚打光」。
library;

/// 看起来在要一个「实物」而不是一张画。
bool looksLikeFigureRequest(String text) {
  const List<String> cues = <String>[
    '手办', '模型', '雕像', '雕塑', '摆件', '景品', 'figure', 'figurine',
    'statue', 'model kit', 'garage kit', '高达', '机甲', '初号机', 'eva',
    '机器人', '产品图', '实物', '写实', '照片级', 'photoreal', 'product shot',
  ];
  final String lower = text.toLowerCase();
  return cues.any((String cue) => lower.contains(cue));
}

/// 补上的「摄影棚」参数：机身、镜头、光、材质、背景、成片质感。
const List<String> kFigureTokens = <String>[
  'collectible figure of',
  'premium PVC and ABS plastic, matte airbrushed paint',
  'studio product photography',
  '85mm lens, f/8, slight low angle, full body in frame',
  'three-point softbox lighting, soft rim light, subtle contact shadow',
  'seamless dark grey backdrop with gentle gradient',
  'crisp micro detail, panel lines, weathering decals',
  'shot on full-frame camera, 8k, sharp focus, no motion blur',
];

/// 不想要的东西（手办照最容易翻车的几项）。
const List<String> kFigureNegative = <String>[
  'flat cartoon shading', 'cheap plastic', 'toy-like', 'blurry', 'low resolution',
  'deformed anatomy', 'extra limbs', 'cluttered background', 'watermark', 'text',
  'oversaturated', 'plastic seam lines', 'duplicate parts',
];

/// 中文提示里常见的、会被误翻成「画」的词，换成实物口径。
String _normalizeFigureWording(String text) {
  return text
      .replaceAll('做一个', '一张产品照，主体是')
      .replaceAll('画一个', '一张产品照，主体是')
      .replaceAll('来一个', '一张产品照，主体是');
}

/// 给 ComfyUI（英文侧）的增强：已经带了摄影参数的就不再重复加。
String enrichFigurePrompt(String prompt, {String original = ''}) {
  final String base = prompt.trim();
  final String signal = original.trim().isEmpty ? base : original;
  if (!looksLikeFigureRequest(signal)) return base;
  final String lower = base.toLowerCase();
  final List<String> missing = <String>[
    for (final String token in kFigureTokens)
      if (!lower.contains(token.split(',').first.toLowerCase())) token,
  ];
  if (missing.isEmpty) return base;
  return base.isEmpty ? missing.join(', ') : '$base, ${missing.join(', ')}';
}

/// 负面词：他没给就补默认那几条；给了就并进去，不覆盖。
String figureNegative(String negative, {String original = ''}) {
  final String base = negative.trim();
  final String signal = original.trim().isEmpty ? base : original;
  if (!looksLikeFigureRequest(signal)) return base;
  final String lower = base.toLowerCase();
  final List<String> missing = <String>[
    for (final String token in kFigureNegative)
      if (!lower.contains(token)) token,
  ];
  if (missing.isEmpty) return base;
  return base.isEmpty ? missing.join(', ') : '$base, ${missing.join(', ')}';
}

/// 中文侧：把「做一个」改成「产品照」，让翻译模型别往「插画」上翻。
String figureAwarePrompt(String prompt) {
  if (!looksLikeFigureRequest(prompt)) return prompt;
  return _normalizeFigureWording(prompt);
}
