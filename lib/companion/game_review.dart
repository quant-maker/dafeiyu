/// 作品验收：她写完先过一遍这道门，不合格就别送到主人手上。
///
/// 主人说「老是做一些弱智粗糙的游戏，不好玩也不好看」。原因不是模型不会写，
/// 是她每次都是从零即兴发挥、没人把关：写死画布、灰底灰字、外链图片挂了、
/// 点下去没反应、`alert()` 当界面。这些是**能自动看出来的**，所以设一道门：
/// 不合格就把问题列回给她，让她改，而不是存成一个丑东西。
library;

/// 一条不合格的原因。`fatal` 的必须改；其余是建议。
class GameIssue {
  const GameIssue(this.message, {this.fatal = true});

  final String message;
  final bool fatal;
}

/// 一套家用视觉语言：颜色、字号、圆角、手感。她照着写，出来的东西才像
/// 同一个作者做的，而不是每次换一个粗劣的默认样式。
const String kGameStyleGuide = '''
统一外观（照这个写，别用浏览器默认样式）：
· 底色 #0b1114，卡片 #131b1f，主文字 #e8f1ee，次文字 #93a5a8
· 主色金 #d9b26a（分数、按钮），辅助青 #5fc8b4（生命、进度）
· 字体用 system-ui，标题 22–28px 加粗，正文 14–16px，行高 1.5
· 圆角 14px、内边距 16px、边缘留 16px 安全区
· 按钮要有按压反馈（transform: scale(.96) 或颜色变亮），别用浏览器默认按钮
手感（有没有这个，决定好不好玩）：
· 一局 60 秒以内，一个核心动作反复做，难度随时间递进
· 有分数、有重开、有「再玩一次」的入口
· 命中/失败要有反馈：闪一下、抖一下、弹个字、粒子散开
· 音效用 WebAudio 现场合成（oscillator/gain），不许引音频文件
· 触摸优先：点击区域至少 44×44，别用快捷键
''';

/// 验收。返回空列表就是合格。
List<GameIssue> reviewGame(String html) {
  final String text = html;
  final List<GameIssue> issues = <GameIssue>[];

  // 1. 外链资源：主人可能离线，图挂了整页就废
  if (RegExp(r'''(src|href)\s*=\s*["']https?://''', caseSensitive: false).hasMatch(text) ||
      RegExp(r'''url\(\s*["']?https?://''', caseSensitive: false).hasMatch(text)) {
    issues.add(const GameIssue('引用了外部资源（http/https）。图片、字体、音效都得内联或现场生成。'));
  }

  // 2. alert/confirm/prompt 当界面：在 WebView 里又丑又卡
  if (RegExp(r'\b(alert|confirm|prompt)\s*\(').hasMatch(text)) {
    issues.add(const GameIssue('用了 alert/confirm/prompt 当界面。改成页面里的提示和按钮。'));
  }

  // 3. 尺寸写死：手机上会被裁掉。CSS（960px）和 canvas 属性（width="960"）都算。
  final bool fixedCss =
      RegExp(r'''(width|height)\s*:\s*["']?\d{3,4}px''').hasMatch(text);
  final bool fixedAttr =
      RegExp(r'''<(canvas|div|svg)[^>]*\b(width|height)\s*=\s*["']?\d{3,4}''',
              caseSensitive: false)
          .hasMatch(text);
  if ((fixedCss || fixedAttr) &&
      !RegExp(r'devicePixelRatio|innerWidth|clientWidth|resize').hasMatch(text)) {
    issues.add(const GameIssue('画布/容器尺寸写死了，没跟着窗口走。用 innerWidth/innerHeight 并监听 resize。'));
  }

  // 4. 没有触摸/指针输入
  if (!RegExp(r'(pointerdown|pointermove|pointerup|touchstart|touchmove|touchend|onclick|click\b|keydown)')
      .hasMatch(text)) {
    issues.add(const GameIssue('没绑定任何输入事件，点下去不会有反应。'));
  }

  // 5. 没有动画循环
  if (!RegExp(r'(requestAnimationFrame|setInterval|requestVideoFrameCallback)').hasMatch(text)) {
    issues.add(const GameIssue('没有逐帧循环（requestAnimationFrame），画面不会动。'));
  }

  // three.js 作品：占位符没写，脚本根本不会加载，画面上就什么都没有。
  final bool usesThree = RegExp(r'\bTHREE\s*\.').hasMatch(text);
  if (usesThree && !text.contains('<!--FEIYU_THREE-->')) {
    issues.add(const GameIssue(
      '用了 THREE 但没写占位符 <!--FEIYU_THREE-->，three.js 不会被内联进来，打开就是黑屏。',
    ));
  }
  if (usesThree && !RegExp(r'shadowMap|castShadow').hasMatch(text)) {
    issues.add(const GameIssue(
      'three.js 没开阴影，东西会像贴纸浮在空中。开 shadowMap 并给主光 castShadow。',
      fatal: false,
    ));
  }
  if (usesThree && !text.contains('preserveDrawingBuffer')) {
    issues.add(const GameIssue(
      'WebGL 没开 preserveDrawingBuffer，look 截图会得到一张黑图（她没法自检）。',
      fatal: false,
    ));
  }
  if (usesThree && !RegExp(r'environment|PMREMGenerator|envMap').hasMatch(text)) {
    issues.add(const GameIssue(
      '没有环境反射，材质会死板。抄模板里那段 studioEnv()。',
      fatal: false,
    ));
  }

  // 建议项：外观底线（不拦，但要她知道差在哪）
  final bool hasFont = RegExp(r'font(-family)?\s*:', caseSensitive: false).hasMatch(text);
  if (!hasFont) {
    issues.add(const GameIssue(
      '没写 font-family，出来就是浏览器默认的衬线字（很业余）。抄一段起稿 CSS。',
      fatal: false,
    ));
  }
  final bool hasDepth = RegExp(r'linear-gradient|radial-gradient|box-shadow|border-radius|text-shadow',
          caseSensitive: false)
      .hasMatch(text);
  if (!hasDepth) {
    issues.add(const GameIssue(
      '全是大色块平涂，没有渐变/阴影/圆角——这叫没有层次。',
      fatal: false,
    ));
  }
  final RegExp fontSize = RegExp(r'font-size\s*:\s*(\d+(?:\.\d+)?)px');
  for (final RegExpMatch m in fontSize.allMatches(text)) {
    final double px = double.tryParse(m.group(1) ?? '') ?? 0;
    if (px > 0 && px < 12) {
      issues.add(const GameIssue(
        '有小于 12px 的字，手机上基本看不清。',
        fatal: false,
      ));
      break;
    }
  }

  // 建议项：有分数/重开才像游戏
  if (!RegExp(r'(score|分数|得分)').hasMatch(text)) {
    issues.add(const GameIssue('没有分数，玩完不知道玩得怎样。', fatal: false));
  }
  if (!RegExp(r'(重开|再玩|restart|重新开始)').hasMatch(text)) {
    issues.add(const GameIssue('没有重开的入口，死了就只能退出去。', fatal: false));
  }

  return issues;
}

/// 不合格时回给她的话。
String reviewMessage(List<GameIssue> issues) {
  final List<GameIssue> fatal = <GameIssue>[for (final i in issues) if (i.fatal) i];
  final List<GameIssue> soft = <GameIssue>[for (final i in issues) if (!i.fatal) i];
  if (fatal.isEmpty && soft.isEmpty) return '';
  final StringBuffer buffer = StringBuffer('先别存，这份不过关：');
  for (final GameIssue issue in fatal) {
    buffer.write('\n· ${issue.message}');
  }
  if (soft.isNotEmpty) {
    buffer.write('\n最好补上（丑就是这么来的）：');
    for (final GameIssue issue in soft) {
      buffer.write('\n· ${issue.message}');
    }
  }
  buffer.write('\n\n改完再用同一个 id 交一次（别新建，主人玩的是这一份）。');
  return buffer.toString();
}

/// 是否达到「能存」：必须没有致命问题。
bool passesReview(String html) => !reviewGame(html).any((GameIssue i) => i.fatal);
