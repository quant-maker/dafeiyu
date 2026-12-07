/// 同声传译：把「听到一句 → 翻成目标语言 → 念出来」这条链路里，
/// 不碰硬件、不碰网络的那部分单独放出来。
library;

/// 目标语言：空字符串＝关掉同传，回到普通聊天。
const Map<String, String> kTranslateTargets = <String, String>{
  '': '关（正常聊天）',
  'en': '英语',
  'ja': '日语',
  'ko': '韩语',
  'fr': '法语',
  'de': '德语',
  'es': '西班牙语',
  'ru': '俄语',
  'zh': '中文',
};

String translateTargetName(String code) => kTranslateTargets[code] ?? code;

bool translateEnabled(String target) => target.trim().isNotEmpty;

/// 同传的 system prompt。
///
/// 三条约束都是为了「实时」这个场景，不是通用翻译的礼貌要求：
/// 只输出译文（否则 TTS 会把解释也念出来）、保留数字/专名、听不清就说听不清
/// （编一句通顺的假话比承认没听清更糟：对面会当真）。
String translateSystemPrompt(String target) {
  final String name = translateTargetName(target);
  return '你是同声传译。把用户说的那句${kTranslateTargets.containsKey('zh') ? '话' : ''}'
      '翻成$name。\n'
      '规则：\n'
      '1. 只输出译文本身，不要加引号、不要解释、不要写「译文：」。\n'
      '2. 保持口语的口气，别改成书面语。\n'
      '3. 人名、地名、数字、单位照原样。\n'
      '4. 如果这句听不清或者残缺得没法翻，就只输出「（没听清）」。';
}

/// 把模型回来的东西收拾干净：去掉「译文：」「Translation:」这种前缀、
/// 成对的引号、以及多出来的空行。
String cleanTranslation(String raw) {
  var t = raw.trim();
  if (t.isEmpty) return '';
  // 前缀：译文/翻译/中译英之类的标签
  t = t.replaceFirst(
    RegExp(r'^\s*(译文|翻译|translation|output)\s*[:：]\s*', caseSensitive: false),
    '',
  );
  // 整句被引号包住
  const pairs = <List<String>>[
    <String>['"', '"'],
    <String>["'", "'"],
    <String>['“', '”'],
    <String>['「', '」'],
    <String>['『', '』'],
  ];
  for (final p in pairs) {
    if (t.length >= 2 && t.startsWith(p[0]) && t.endsWith(p[1])) {
      t = t.substring(1, t.length - 1).trim();
      break;
    }
  }
  // 折叠多余空行
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

/// 同传时要不要念出来：一句都没翻出来就别念。
bool shouldSpeakTranslation(String text) {
  final t = text.trim();
  if (t.isEmpty) return false;
  if (t == '（没听清）' || t == '(没听清)') return false;
  return true;
}
