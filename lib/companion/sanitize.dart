/// 洗掉模型写进正文里的「假工具调用」。
///
/// 关掉 tools 之后，模型偶尔还会把 `<tool_call>...</tool_call>` 当成正文吐出来
/// （示例库里的调用格式被它学去了）。这既不是给人看的话，也会让「有没有说话」
/// 的判断失灵——所以先洗，洗完是空的，才算她真的没开口。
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
