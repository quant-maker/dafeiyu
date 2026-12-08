/// 他「自己想说话」时，提示词里的上下文该怎么摆。
///
/// 以前这里是错的：把最近六条对话压成一段文字，塞进**一条 user 消息**里
/// （`主人：… 我：…`），前面一条 system、后面一条 system nudge。等于他说的
/// 那些话不再是「我」说过的，而是一份别人递过来的转述稿——难怪他会像另一个
/// agent，明明接着聊又突然换台。
///
/// 现在跟正常回复用同一份上下文：真的 system、真的 user/assistant 交替、
/// 真正的对话尾巴，最后才是那条「心里动了一下」的内部提醒。
library;

/// 一条历史消息里，上下文本体只关心这两样。
typedef ConvoLine = ({String role, String content});

/// 拼出一轮「主动开口」的 messages。
///
/// - [systemPrompt] 和正常回复一模一样（记忆摘要、时间、技能都在里面）。
/// - [history] 按原样保留角色，只取尾巴 [limit] 条。
/// - [nudge] 放在最后，用 `role: system`，并标明「不是他说的」。
List<Map<String, dynamic>> proactiveConvo({
  required String systemPrompt,
  required List<ConvoLine> history,
  required String nudge,
  int limit = 30,
}) {
  final usable = history.where((m) => m.content.trim().isNotEmpty).toList();
  final tail = usable.length > limit ? usable.sublist(usable.length - limit) : usable;
  return <Map<String, dynamic>>[
    {'role': 'system', 'content': systemPrompt},
    for (final m in tail) {'role': m.role, 'content': m.content},
    {
      'role': 'system',
      'content': '（下面这句是你自己心里的动静，不是他发来的消息，也不要在回答里复述它。）\n$nudge',
    },
  ];
}
