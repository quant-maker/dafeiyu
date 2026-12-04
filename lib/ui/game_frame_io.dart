/// 安卓/桌面上渲染她写的 HTML：WebView。
library;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../companion/game.dart';
import '../companion/shot_bridge.dart';

class GameFrame extends StatefulWidget {
  const GameFrame({super.key, required this.html});

  final String html;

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
    if (oldWidget.html != widget.html) _load();
  }

  void _load() {
    _controller.loadHtmlString(
        Game.defaultStyle + widget.html + kShotScript);
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
