/// 她得知道自己这一版被改了什么。
///
/// 主人问「这版更新对你有哪些变化」，她答：现在不用等你开口、隔几分钟醒一次、
/// 记性 Lv1 说忘就忘。全错：心跳是几个月前就有的；记性没有等级，那是她编的。
///
/// 她不是想骗人——她确实没有任何渠道知道版本变了。那就把改动喂给她，
/// 并且说明「记性」这件事按真实条数讲，不许自己打等级。
library;

/// 当前版本。发版时和 pubspec / tag 一起改。
const String kFeiyuVersion = '0.35.0';

/// 最近几版真正发生在她身上的事（只写对话里说得出口的）。
const List<({String version, String note})> kChangeNotes = <({String version, String note})>[
  (
    version: '0.35.0',
    note: '搜东西先用 Tavily / Exa / TinyFish 的免 key 接口（真标题真摘要，一两秒回来），'
        '三家都不行才退回去抓结果页；不用注册、不用填 key。',
  ),
  (
    version: '0.34.0',
    note: '搜东西这层拆开了：谁去搜可以换（免 key 抓页面 / Tavily / Exa / Brave / Serper），'
        '填了 key 就走 API，没填也不会哑；换后端下一句就生效。',
  ),
  (
    version: '0.33.0',
    note: '搜索换了真能走通的路子（360、必应 RSS），搜到标题会先打开网页读完再开口；'
        '你问正经事的时候不再拿一两句糊过去，会把查到的东西说清楚。',
  ),
  (
    version: '0.32.1',
    note: '桌面图标换回你熟悉的那张头像鱼（之前手绘的鲸鱼版删掉了），'
        '手机、浏览器标签页、安装后的小图标用的都是同一张。',
  ),
  (
    version: '0.32.0',
    note: '打不开网页时她自己会换路（GitHub 文件走 raw / jsdelivr，其它走代抓），'
        '不再试一次就回「打不开」，也不会问你要不要换镜像。',
  ),
  (
    version: '0.31.0',
    note: '做事的时候输入框上面有状态条：在做什么、过了几秒、超过一分钟会提醒可以停，'
        '旁边就是停止键。',
  ),
  (
    version: '0.30.0',
    note: '本机语音和合成的模型改成随包带清单、多线路下载，不再依赖打不开的镜像站。',
  ),
  (
    version: '0.29.1',
    note: '时间不再写进聊天正文（她之前把时间戳学进了回复，一开口就是「〔16:54〕」，很出戏）；'
        '现在时间在后台给她看，她答得出先后，但不会念出来。',
  ),
  (
    version: '0.29.0',
    note: '她现在知道自己是什么版本、每一版改了什么，也知道自己记着多少件事——'
        '不会再拿老功能当新变化，也不会自己编个等级糊弄过去。',
  ),
  (
    version: '0.28.0',
    note: '不再每句都追问你、也不再分析自己怎么说话；'
        '主动开口不再只播新闻，会讲自己在琢磨的事；她开始有自己的"这一阵"可以聊。',
  ),
  (
    version: '0.27.0',
    note: '时间感修好了：她看得见每条消息是什么时候发的，也分得清'
        '"他上次开口"和"我自己上一条"，不会再把隔夜说成刚才。',
  ),
  (
    version: '0.26.0',
    note: '交给电脑的活有了时限和次数上限，跑完就收；叫停是真的会停。',
  ),
  (
    version: '0.24.0',
    note: '她读过的东西会存下来（标题、链接、摘要），想不起出处时能回查；'
        '多选复制消息也做好了。',
  ),
];

/// 给提示词的那一小段「你这一版」。
///
/// [facts] 是长期记住的事的条数，[footprints] 是足迹条数——这两个数字让她
/// 能老实回答「你记性怎么样」，而不是编一个等级。
String versionNote({
  required int facts,
  required int footprints,
  bool memoryEnabled = true,
}) {
  final List<({String version, String note})> recent =
      kChangeNotes.length > 3 ? kChangeNotes.sublist(0, 3) : kChangeNotes;
  final StringBuffer buf = StringBuffer('你现在是 v$kFeiyuVersion。');
  if (recent.isNotEmpty) {
    buf.write('最近这几版改在你身上的事：'
        '${recent.map((e) => 'v${e.version}：${e.note}').join(' ')}');
  }
  buf.write('要是主人问「这版更新对你有什么变化」，就按上面说的答，'
      '别把老功能说成新变化，也别猜。');
  if (memoryEnabled) {
    buf.write('另外——你没有「记性等级」这种东西，别给自己打 Lv1、Lv2。'
        '他问起你能记住什么，就照实说：你现在记着 $facts 条关于他的事，'
        '还有 $footprints 条足迹；细节想不起来就问他，不要编。');
  }
  return buf.toString();
}
