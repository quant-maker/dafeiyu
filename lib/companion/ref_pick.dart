/// 参考图不一定来自网上。
///
/// 三种来源，都该能用：
/// 1. 主人直接发的照片
/// 2. 她自己在对话里画的（draw 出来的那张）
/// 3. 她 find_reference 从网上抓的
///
/// 只要在对话里出现过，就算「手上有的图」。这里负责把它捞出来。
library;

/// 从对话里挑最新一张能用的图。
///
/// 入参按时间顺序给（旧→新）；`usable` 通常是 `isUsableImageBase64`。
/// 拿不到就返回 null，别返回半张坏图。
String? newestUsableImage(
  Iterable<String?> images,
  bool Function(String) usable,
) {
  String? found;
  for (final String? img in images) {
    if (img == null) continue;
    final String t = img.trim();
    if (t.isEmpty) continue;
    if (!usable(t)) continue;
    found = t;
  }
  return found;
}
