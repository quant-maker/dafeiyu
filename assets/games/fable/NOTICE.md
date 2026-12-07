# 内置作品来源与使用范围

这个目录里收的是**别人写的**游戏，不是大肥鱼自己做的。它们来自
<https://www.cc-ai.cn/fable-games/index.html> 的「离线可玩」归档（数据取自
`games.json`），入口页与附属资源按原路径镜像。

## 使用范围（先看这条）

**仅供本人私下使用，不要把带这些资源的包公开发布或再分发。**

- 站点自己的声明：内容仅供个人学习与交流，不作商业用途，版权归原作者。
- GitHub 上**没有 LICENSE 文件 = 保留所有权利**，不等于可以随便拿走。
- 所以这些文件属于「本地私用」，一旦要公开分发（发版、上架、给别人装），
  必须先把下面标着「保留所有权利」的删掉。

## 逐项许可情况（核对于 2026-12-07）

| 作品 | 目录 | 上游 | 许可证 |
| --- | --- | --- | --- |
| 突突车：让开老板 | `games/tuktuk/` | github.com/basemazab/tuktuk | **MIT**（可再分发，保留版权声明） |
| 余烬深渊 | `games/emberdeep/` | github.com/DNDNoob/EmberDeep | 无（保留所有权利） |
| 星辰猎手 | `games/sternenjaeger/` | github.com/oldzitterhand/sternenjaeger | 无（保留所有权利） |
| 羽球对决 | `games/shuttlestrike/` | github.com/fedifianto/shuttlestrike | 无（保留所有权利） |
| 代达罗斯 | `games/daedalus/` | github.com/S77FFY/daedalus | 无（保留所有权利） |
| 宇宙临时工 | `games/fivemin/` | github.com/masugus/fable5.2-5min-game | 无（保留所有权利） |
| 几猫3A大作 | `games/webshoot/` | github.com/Fangshuming-star/fable-5.2-Web-shooting-game | 无（保留所有权利） |
| 破晓 / 鹰旗 | `games/randomgame/` | github.com/GavinLOrio/Fable-5.2-random-game | 无（保留所有权利） |
| 顶点赛道 | `games/gametest/` | github.com/Adnanabbas17/Fable-5.2-game-test | 无（保留所有权利） |
| 病原体防线 | `games/towerdefence/` | github.com/DraftRelic275/Claude-Tower-Defence-Game | 无（保留所有权利） |
| 盐线 | `games/saltline/` | claude.ai artifact（汉化版仓库 1873575791/saltline-fable-5.2） | 未标注 |
| 水所收藏 | `games/_mirror/what-the-water-keeps/` | what-the-water-keeps.vercel.app | 未标注 |
| 灯落 | `games/_mirror/lanternfall/` | loktar00.github.io/lanternfall | 未标注 |

`games/_shared/` 是这些页面共用的字体与 mediapipe 资源，随原件一起镜像。

## 如果要公开发布

按这个顺序处理，最省事：

1. 只留 `tuktuk`（MIT，把它的 LICENSE 一起放进来）和自己写的作品
2. 其余目录整体删除，`lib/companion/builtin_games.dart` 里对应的条目一起删
3. 重新 `flutter build`，否则资源还会打进包

自定义作品（`assets/games/dust_breach.html`）才是这个 App 自己的东西，不在上面的限制里。
