/// 外观底线：一套可以直接抄的样式 + 一份自查清单。
///
/// 主人连着两次说「丑」：手办丑、游戏也丑。问题不是她不会写代码，是没人给她
/// 起稿的底子——每次从零开始，出来就是浏览器默认字体、纯色方块、没有层次。
/// 这里给两样东西：
///
/// 1. `kDesignKitCss`：一段能直接粘进作品的 CSS（配色、字号、面板、按钮、网格）
/// 2. `kDesignChecklist`：交稿前必须自己过一遍的问题
///
/// 样式是给她的**起稿**，不是限制——她可以改，但得比这个好。
library;

/// 起稿用的 CSS。刻意只用一个 `<style>`，不引任何外部字体/图标。
const String kDesignKitCss = '''
:root{
  --bg:#0b1114;      /* 底 */
  --panel:#131b1f;   /* 面板 */
  --line:#22303a;    /* 分隔线 */
  --text:#e8f1ee;    /* 主文字 */
  --muted:#93a5a8;   /* 次文字 */
  --gold:#d9b26a;    /* 主色：分数、行动按钮 */
  --teal:#5fc8b4;    /* 辅助：进度、生命 */
  --danger:#e06c5a;  /* 失败、警告 */
  --r:14px;          /* 圆角 */
}
*{box-sizing:border-box}
html,body{margin:0;height:100%;background:radial-gradient(120% 90% at 50% 0%,#16222a 0%,var(--bg) 60%);
  color:var(--text);font:15px/1.5 system-ui,-apple-system,"PingFang SC",sans-serif;
  -webkit-font-smoothing:antialiased;overflow:hidden}
h1,h2{font-weight:700;letter-spacing:-.01em;margin:.2em 0}
h1{font-size:26px}h2{font-size:19px}
.muted{color:var(--muted)}
button{font:inherit;color:var(--text);background:#1b262c;border:1px solid var(--line);
  border-radius:12px;padding:11px 18px;min-height:44px;cursor:pointer;
  transition:transform .12s ease,background .18s ease,border-color .18s ease}
button:hover{background:#22303a;border-color:#31454f}
button:active{transform:scale(.96)}
button.primary{background:linear-gradient(180deg,#e6c07a,#c99a4f);color:#20180a;
  border:none;font-weight:700;box-shadow:0 6px 18px rgba(217,178,106,.28)}
.card{background:linear-gradient(180deg,#161f24,#111a1e);border:1px solid var(--line);
  border-radius:var(--r);padding:16px;box-shadow:0 12px 30px rgba(0,0,0,.35)}
.score{font-variant-numeric:tabular-nums;font-weight:700;font-size:22px;color:var(--gold)}
.hud{position:absolute;inset:12px 14px auto;display:flex;justify-content:space-between;
  align-items:flex-start;pointer-events:none}
.glow{text-shadow:0 0 18px rgba(217,178,106,.45)}
canvas{display:block;touch-action:none}
''';

/// 交稿前自己过一遍。不是走形式：这几条正对应主人说的「弱智粗糙」。
const String kDesignChecklist = '''
交稿前自己过一遍，有一条答不上就先别交：
1. 遮住标题，别人能看出这是什么吗？（主题要能在画面里认出来）
2. 有没有层次：底 / 面板 / 内容 / 强调，至少三层；全是同一个颜色就是没有
3. 字：标题比正文大且粗，正文不小于 13px，别用浏览器默认衬线字体
4. 留白：元素之间是不是 ≥8px 的倍数，边缘有没有 12px 安全区
5. 反馈：点下去、成功、失败，各有不同的视觉反应（缩放/闪光/抖动/文字）
6. 动效：所有变化都有过渡（120～250ms），别硬切
7. 颜色：主色只用一个（金），辅助一个（青），其余是灰阶
8. 这画面截一张图，你愿意自己发到群里吗？不愿意就重做
''';

/// 给模型的完整外观要求（进 make_game 的描述）：起稿样式 + 自查清单。
const String kLookRules = '$kDesignKitCss\n$kDesignChecklist';
