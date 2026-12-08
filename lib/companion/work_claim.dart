/// 「他说做好了」这句话本身的识别。
///
/// 为什么要单独拎出来测：主人报过「它说发布了作品，但我看不到」。那一轮
/// make_game 要么被验收退回、要么根本没调——工具侧是清楚的，只有他那句话
/// 是错的。App 只能靠「话」和「账」对不上来发现问题，所以这句话的识别不能
/// 靠感觉，得有测试盯着：既要认出「做好了」，也不能把所有带「完成」的正常
/// 对话都当成谎报。
library;

/// 他这句话是不是在宣称「作品已经做好/发布」。
bool claimsWorkDone(String reply) {
  final String text = reply.replaceAll(RegExp(r'\s+'), '');
  if (text.isEmpty) return false;
  // 明确的交付说法。
  if (RegExp(r'(做好了|做好啦|做完了|做完啦|弄好了|存好了|保存好了|已经做好|已经存)')
      .hasMatch(text)) {
    return true;
  }
  // 「你可以去作品里看/打开玩了」这种，等于在说已经入库。
  // 注意别把「我去作品里看了一下」也算上——那是他自己在看, 不是在交付。
  if (RegExp(r'你[^。！？\n]{0,10}(作品里|游戏里)').hasMatch(text) &&
      RegExp(r'(看|玩|打开)').hasMatch(text)) {
    return true;
  }
  // 「发布了/上线了」——但「还没发布」「发布不了」不算。
  final RegExp publish = RegExp(r'(发布|上线)');
  if (publish.hasMatch(text) &&
      !RegExp(r'(没|不|无法|不能|别|再)(发布|上线|做好|完成)').hasMatch(text)) {
    return true;
  }
  return false;
}
