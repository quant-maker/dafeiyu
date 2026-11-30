# 大肥鱼 · dafeiyu

一个能装进口袋的 AI 伴侣客户端：**自己的 Key、随便换模型、数据只留本机**。

- Android：Flutter 原生 App（APK 16 MB 左右，arm64）
- Web：同一套代码编成静态站，本地起一个小服务器即可用
- 模型：任何 OpenAI 兼容接口（`/chat/completions` + `/models`）
- 隐私：API Key、对话、记忆都只存在设备本地，不经过任何第三方服务器

## 功能

| 功能 | 说明 |
|---|---|
| 流式对话 | SSE 逐字输出，可随时中断 |
| 语音输入 | 录音后转写：手机默认走本机离线模型（Dolphin / SenseVoice，下载一次，不用 Key）；Web 走浏览器 Web Speech，也可切云端转写 |
| 语音朗读 | 默认系统 TTS（不花钱、不用 Key）；可选本机 Kokoro（离线，下载一次） |
| 拍照 / 选图 | 以 OpenAI `image_url` content part 发给视觉模型 |
| 自动记忆 | 每 3 轮抽取一次关于主人的长期事实，存本地 SQLite，按重要度保留并注入 system prompt |
| 记忆库 | drift/SQLite：事实 / 情景 / 实体 / 关系 / 分层块，向量 int8 量化后本地检索 |
| 记忆星图 | 三维星系：社区是「信息交换密集区」，实体之间是带弧度的神经突触，亮光沿着突触流；拖一下转视角，双指点进去看层级 |
| 人设可改 | 内置一段「大肥鱼」system prompt，随时替换 |
| 模型下拉 | 从 `/models` 拉取列表，也可手填 |

## 目录

```
lib/                    Flutter 客户端（main.dart 为入口与核心编排）
  ui/ scene/ voice/     界面、房间场景、语音
  memory/ companion/    记忆归档、主动搭话引擎
  feeds/ comfy/         足迹、ComfyUI 出图
server/server.mjs       本地 Web 服务器：托管页面 + 反代 /v1（解决浏览器 CORS）
tools/                  本地构建脚本（Windows / PowerShell，仅 Web）
  build-web.ps1         编译 Web 版（在仓库根目录直接构建）
  fetch-web-assets.ps1  刷新 web/sqlite3.wasm 与 web/drift_worker.js（换 drift 版本时跑）
  install-toolchain.ps1 无管理员安装 JDK + Android SDK + Flutter
.github/workflows/      CI：打 tag 时构建并发布 Android APK / macOS / Web
```

## 构建

本地只构建 Web；Android APK / macOS / Web 包由 GitHub Actions 在打 tag 时发布（见 `.github/workflows/build.yml`）。

### Web（本地）

```powershell
tools\build-web.ps1          # 产物：build\web
node server/server.mjs       # 打开 http://127.0.0.1:8090
```

页面的 Base URL 会自动取当前 origin + `/v1`，直接走本地反代，不会被 CORS 拦。

### ComfyUI 一键启动（仅 Web）

`server.mjs` 多了 `/comfyctl/{health,start,stop}`：会话页长按画笔、或者绘画页右上角 ▶，
就能在这台电脑上启停 ComfyUI，不用再回桌面双击 bat。默认找
`%USERPROFILE%\WorkSpace\sexy\run_comfy_hidden.cmd`（你们那套 supervisor），
装在别处就用环境变量改：

```powershell
$env:COMFY_DIR   = 'D:\ComfyUI'                       # 安装目录
$env:COMFY_START = 'D:\ComfyUI\run_hidden.cmd'        # 启动脚本（会常驻）
node server/server.mjs
```

停止时服务端会写 `stop.flag` 并杀掉 8188 的监听进程，和 `停止大肥鱼.cmd` 的握手方式一致。

内置了两套文生图工作流（设置 → ComfyUI 一键切换）：**SD-Turbo** 是默认值，4 步出图、CPU 也能跑；
**Z-Image Turbo** 8 步、质量更好，需要显卡和 `z_image_turbo_bf16` / `qwen_3_4b` / `ae` 三个模型文件。

提示词中英文都能写：这类模型的文本编码器只认英文，中文会先由对话模型翻成英文再送进 ComfyUI
（否则出来就是那张灰糊糊的「水墨画」）。翻译结果按原文缓存，同一句话不会重复花 token。

### 离线语音（不用 Key）

语音识别默认走本机模型：Dolphin（99 MB，快）或 SenseVoice（228 MB，方言更强），
在设置 → 声音 → 语音识别里下载一次，之后录音在手机上转文字，断网也能用。
语音朗读默认用系统 TTS，同样不需要 Key；想要更自然的声音可以切「本机 Kokoro」（147 MB）。

模型从 `hf-mirror.com` 拉（GitHub 在国内经常解析不了），下不动会自动退回 GitHub。

### 心跳（她自己活着的那部分）

不是「你多久没说话所以我来找你」，而是她自己有心跳：每 3~8 分钟醒一下，
看时间、记一笔，时不时出门逛 HN / V2EX / 华尔街见闻，
遇到眼熟的名字会记住（同一来源同一个人），觉得有意思就写进「她的足迹」。
她也有自己此刻在干什么（按钟点轮换，半小时内不会自相矛盾），可以顺口讲给你听。

说不说话没有配额，也没有「最少隔几分钟」的规矩：她的提示词里写着
「什么时候说、说多少，你自己掂量」，掂量的依据是感觉——他多久没应、他刚才的语气、
你心里到底有没有东西想说。她连着说了几句没人接会自己收着，聊得正热会多说两句，
深夜会轻一点。这套判断有单元测试（`moodLine`），但它是**感受**，不是政策。
唯一留在本机的只有两条工程护栏：同一时刻不并发两次发言、最近两分钟内不重复自问。

心跳只在 App 开着时跳，这点她也知道，不会答应「我今晚一定找你」这种做不到的事。

**热聊里她会追一句。** 她回完话，如果 50 秒到 2 分钟内你没接，她会自己再补一条
（接着说完，或者真的问你一个具体的问题）——人聊天不是一问一答就停。
判断条件在 `followUpWorthTrying()`：你已经回了、或者她连说两句没人接、或者话题已经
冷过 15 分钟，就不追。回复本身也被要求「挑一个点接住或反问一句」，
不是「嗯」「哦」「哈哈」了事。

设置 → 记忆与会话 → 主动开口：开关（新的安装默认打开）、
安静多久算你不在、「现在试一次」，以及一行心跳状态
（上次跳的时间、今天跳了几次、刚才逛到了什么）。

### 她的精神口粮（token 账本）

每次调用都会在流式响应的最后一帧里带 `usage`，App 把它记下来：今天几次、读了多少、
说了多少，以及累计。被问「你今天用了我多少 token」时，她按真实数字回答；
接口没报数的调用就不算，她也不会自己编一个更大的数。设置 → 关于 里能看到同一行。

只记接口真的报了的量（`stream_options.include_usage`）；顺手关掉猜测。

### 上网查东西（search_web）

问「XX 离职是怎么回事」这种当下的事，她得先搜再答，不能拿训练数据硬猜。

- 网页那一路按这个顺序试：填了搜索 key 就走 **Tavily**（有把握）；没填就抓结果页——
  **DuckDuckGo html → 百度移动版 → 必应**，谁先给出沾边的结果就用谁。Google News 一直跟着当加料。
  Web 版浏览器抓不了跨域，走 `server/server.mjs` 的 `/search?q=` 反代；手机端直接抓。
- 2026-11 的实情：必应在这台机器上是**无限 301**（cn 和 www 都跳不回来），
  DDG 和百度对同一个出口各给约一次好脸，再问就是 202 反爬或「百度安全验证」。
  所以每家失败后**晾十分钟**（`_engineBlockedUntil` / `engineBlockedUntil`），
  同一句话十分钟内也不重复搜（`searchCache`），把额度留给真正不同的问法。
- 想要稳，就在 设置 → 上网搜索 填一个 Tavily key（免费额度 1000 次/月）。
  填了以后 web 端会把 key 递给 server，手机端直接调 API，两条路都不再受出口被限流的影响。
- 新闻条目只给标题这一级，而且**不给链接**——Google News 给的是要 JS 才落地的跳转地址，
  给她一个打不开的网址，她就会当成「我引用过了」。要细节就走 `fetch_url`。
- 中文引擎爱塞泛结果（搜「唐飞虎」给你「唐朝」「唐 EV」），标题里一个关键词都不含的直接丢掉。
- 只有新闻回来、网页是空的时候，工具回执会明写「别把这些新闻说成我找到那个帖子」；
  两条线都空则要她说清没搜到、问主人要链接，别编。
- 搜不到就明说搜不到；工具轮次里重复调同一个东西会被拦下，别把预算烧在死链接上。
- **工具跑完没开口，绝不会就这么消失**：先关掉工具让她用已有信息说一句；
  还是不说，就留一句诚实话（「没找到能对得上的东西」），同时洗掉模型写进正文的
  `<tool_call>` 假调用。这条是 v0.19.1 修的 bug：之前会空回复，气泡被当成异常删掉，
  看起来就是「闪了一下没反应」。

### 记忆星图（三维）

星图不是一张平面图，而是一小团星系：坐标是 0..1 的三维点，画的时候做透视投影，
近大远小、前亮后暗。

- **层级靠纵深**：重要且常被点亮的实体被拉向内圈（核心），旧事沉到外圈、背面、变暗。
  拉六成，留四成给力导向，免得变成三个整齐的同心球。
- **信息交换密集区**：社区（标签传播）聚成团，重心处铺一层很淡的光，成员越多越亮。
- **神经突触**：实体之间的边画成向星系外侧弯的弧，浮在球面上，不穿过球心。
  每个社区一个色系（青 / 琥珀 / 蓝 / 紫 / 橘 / 绿）。
- **流动的亮光**：小光点沿突触跑，边越重跑得越快——那是「记忆正在被调用」的样子。
- 交互：拖一下转视角（自转 2 分钟一圈）、双指缩放、点一颗星听她讲这件，
  底部时间滑杆往回拉就能看见记忆一层层长出来。

变体（三维布局、透视投影、密集区计算）在 `lib/memory/galaxy.dart`，画面在
`lib/memory/galaxy_view.dart`，页面在 `lib/memory/galaxy_page.dart`。
`test/galaxy3d_test.dart` 测数学，`test/galaxy_render_test.dart` 会离线渲一张
`tmp/galaxy_preview.png`，用来肉眼看得不得劲。

### 指挥台（手机上指挥电脑上的 DSH）

她自己在手机上只有一个模型和几个工具；真正能改代码、跑命令、翻文件的是电脑上的
DSH。这条线让她**在聊天里**决定要不要把活派过去：你说「让电脑跑一下测试」，
她调 `dsh_task`，桥把任务交给 ACP，干完把结果收成一句话还给她。

不用另开页面，和 ComfyUI 一个路子——工具而已。设置 → 指挥台 → 「打开指挥台」
还能看到它干活的实时流水（排查问题时有用），但日常就该在聊天里用完就走。

她看到的是「干完了 / 没干成 + 动过什么 + 它最后说了什么」，看不到命令输出的细节；
没干成时报告里明写「别编结果」，提权被拦也会照实说。

为什么不是「直接开 dsh web」：web 的 `/api` 是按版本生成的私有 RPC（Typert 描述符），
第三方接它等于每次升级都要跟着改；而 ACP 是标准协议，`dsh --profile acp` 就在 stdio 上
说 JSON-RPC。桥（`server/dsh.mjs`）只做一件事——把 stdio 摊平成 HTTP：

```
手机 POST /toolbox/dsh/task    {"prompt":"跑一遍测试"}   -> {"taskId":...}
手机 GET  /toolbox/dsh/events?since=12                   -> 文本/工具/用量/审批
手机 POST /toolbox/dsh/answer  {"requestId":7,"optionId":"allow_once"}
手机 POST /toolbox/dsh/cancel
```

电脑这边一条命令起来（`FEIYU_TOOLBOX=1` 才开，默认是关的）：

```powershell
$env:FEIYU_TOOLBOX='1'
$env:FEIYU_TOKEN='你自己定一个口令'
$env:FEIYU_HOST='0.0.0.0'          # 手机要连，就得听局域网
$env:FEIYU_DSH_ROOT='C:\path\to\your\repo'   # 它只能在这个目录里动手
$env:DEEPSEEK_API_KEY='sk-...'     # acp profile 默认走 deepseek-official
node server/server.mjs
```

用别的 OpenAI 兼容网关就看 `server/dsh-acp.patch.yml`，带上
`FEIYU_DSH_PATCH` / `FEIYU_DSH_BASE_URL` / `FEIYU_DSH_MODEL_NAME`。

手机端：设置 → 指挥台 → 填地址（`http://<电脑IP>:8091`）和口令 → 测试连接。
通了就可以直接聊天了：说「让电脑上的 DSH 跑一遍测试」，她自己会接这活。

「它想提权时自动放行」默认关着：DSH 想动到 `FEIYU_DSH_ROOT` 外面时会被拦下来，
她如实告诉你卡在哪。开着省事，但那条线就没有第二道门了。

边界：它被 `FEIYU_DSH_ROOT` 关在一个目录里；那条通道一旦绑到局域网，同 Wi-Fi 的
人就够得着她电脑上的 shell——所以口令别留空，用完把 `FEIYU_TOOLBOX` 关掉。
屏幕上看到的工具调用、命令输出都是真的，没有一条是摆样子。

### 人设与技能库

默认人设是「热情、活泼、话很多」，会主动分享自己看到的和刚干完的事。
旧的两版内置人设（早期鲸鱼、量化研究员）在读取设置时会自动迁到这一版；
自己改过人设的不动。

「她的技能」是一本真账：聊天、记性、查资料、看图、画画、翻译、听说，
每次真的用到（抓网页、存记忆、出图、翻译提示词、语音转写）才涨经验，
升级门槛递增（12 + 等级 × 8 点），升级时对话上方会闪一行提示。
设置 → 记忆与会话 → 她的技能 里能看到每项的等级、熟练度和一句评语。

### Android（CI）

推 `v*` tag 或在 Actions 手动触发 `build` 工作流，会产出 arm64 APK 并挂到 Release，无需本地构建。

## 安全与边界

- 仓库里 `lib/main.dart` 只保存占位符 `__FEIYU_KEY__`。CI 在存在 `FEIYU_KEY` secret 时注入；本地 Web 构建不注入，首次运行在设置里手填 Key。
- 把 Web 目录部署到公网前，务必改成运行时输入 Key，否则等于公开你的 Key。
- 自动记忆会产生额外模型调用（每 3 轮一次，很短），可在设置里关闭。

## 状态

v0.15.7：记忆系统 P0 落地（SQLite/drift，取代原来的 24 条便利贴与单 JSON 归档，旧数据自动迁移）。四层记忆（工作 / 情景 / 事实 / 分层块）与星图可视化见 `docs/memory-design.md`，P1–P5 按那份文档推进。
