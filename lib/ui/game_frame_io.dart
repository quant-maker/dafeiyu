/// 安卓/桌面上渲染游戏页面：WebView。
///
/// 两种来源：
/// · [html]：她写的一段 HTML，直接塞进去
/// · [url]：内置的整目录游戏，走 loadFlutterAsset，让相对路径能找到自己的
///   js/css/字体（先落盘再加载，Android 不允许 WebView 直接读别的目录）
library;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../companion/game.dart';
import '../companion/shot_bridge.dart';

class GameFrame extends StatefulWidget {
  const GameFrame({super.key, this.html = '', this.url});

  final String html;

  /// 内置整目录游戏的入口 asset（例如 assets/games/fable/games/x/index.html）。
  final String? url;

  @override
  State<GameFrame> createState() => _GameFrameState();
}

class _GameFrameState extends State<GameFrame> {
  late final WebViewController _controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(const Color(0xFF0B1114));

  @override
  void initState() {
    super.initState();
    _load();
    // 截图：直接调页面里注入的 __feiyuShot()，拿回来是 dataURL 字符串。
    ShotBridge.registerShooter(() async {
      try {
        final Object r = await _controller
            .runJavaScriptReturningResult('window.__feiyuShot ? __feiyuShot() : ""');
        ShotBridge.deliver(r.toString());
      } catch (_) {
        ShotBridge.fail();
      }
    });
  }

  @override
  void didUpdateWidget(GameFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html || oldWidget.url != widget.url) _load();
  }

  void _load() {
    final String? asset = widget.url;
    if (asset != null && asset.isNotEmpty) {
      _controller.loadFlutterAsset(asset);
      return;
    }
    _controller.loadHtmlString(Game.defaultStyle + widget.html + kShotScript);
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
