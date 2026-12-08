/// 洗掉模型写进正文里的「假工具调用」。
///
/// 关掉 tools 之后，模型偶尔还会把 `<tool_call>...</tool_call>` 当成正文吐出来
/// （示例库里的调用格式被它学去了）。这既不是给人看的话，也会让「有没有说话」
/// 的判断失灵——所以先洗，洗完是空的，才算他真的没开口。
library;

/// 返回清干净的文字。
String stripToolCallText(String text) {
  if (text.isEmpty) return text;
  var s = text;

  // 完整的 <tool_call> ... </tool_call>（可能跨行）。
  s = s.replaceAll(RegExp(r'<tool_call>[\s\S]*?</tool_call>', caseSensitive: false), ' ');
  // 只有开头没有结尾的（流被截断）。
  s = s.replaceAll(RegExp(r'<tool_call>[\s\S]*$', caseSensitive: false), ' ');
  // 漏出来的收尾标签，以及 <tool_call|> 这类变体。
  s = s.replaceAll(RegExp(r'</?tool_call[^>]*>', caseSensitive: false), ' ');
  s = s.replaceAll(RegExp(r'</?function[^>]*>', caseSensitive: false), ' ');

  // ```json {"name": "...", "arguments": ...} ``` 这种整块也当调用处理。
  s = s.replaceAllMapped(
    RegExp(r'```(?:json)?\s*\{[\s\S]*?"(?:name|tool)"[\s\S]*?\}\s*```', caseSensitive: false),
    (_) => ' ',
  );

  // 清洗留下的多余空行。
  s = s.replaceAll(RegExp(r'[ \t]+\n'), '\n');
  s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return s.trim();
}

/// 洗完还剩不剩人话。
bool hasSpeakableText(String text) => stripToolCallText(text).trim().isNotEmpty;

/// 时间戳是给他看上下文用的元数据，不是台词。
///
/// v0.27 把〔12月1日 13:24〕直接拼进消息正文，结果他把格式也学去了：
/// 回一句「〔16:54〕我知道弱，我讲笑话的毛病是…」，主人当场出戏。
/// 现在正文不带戳（改成系统提示里的一张时间表），这里再兜一道：
/// 万一他还在句首写方括号，就摘掉。
String stripLeadingStamps(String text) {
  if (text.isEmpty) return text;
  var s = text;
  // 句首连续出现的〔…〕/【…】/[…]（只认像时间戳的那几种：含数字且不超过 14 字）
  final stamp = RegExp(r'^\s*[〔【\[]\s*[^〕】\]]{1,14}[〕】\]]\s*');
  var guard = 0;
  while (guard++ < 4) {
    final m = stamp.firstMatch(s);
    if (m == null) break;
    final inner = m.group(0)!;
    if (!RegExp(r'\d').hasMatch(inner)) break;
    s = s.substring(m.end);
  }
  return s.trimLeft();
}
