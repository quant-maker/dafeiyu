/// 安卓/桌面上渲染她写的 HTML：WebView。
library;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../companion/game.dart';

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
  }

  @override
  void didUpdateWidget(GameFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) _load();
  }

  void _load() {
    _controller.loadHtmlString('${Game.defaultStyle}${widget.html}');
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
