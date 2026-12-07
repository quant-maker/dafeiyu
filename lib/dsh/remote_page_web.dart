// ignore_for_file: deprecated_member_use
/// web：用 iframe 打开电脑上的 DSH 网页。
///
/// 这里**不加 sandbox**：DSH 的页面要靠同源 cookie 去调它自己的 /api，
/// 加了 sandbox（没有 allow-same-origin）就变成不透明源，接口全 401。
/// 打开的是我们自己的 DSH，不是陌生页面，这个取舍是有意的。
library;

// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
// ignore: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

class RemoteDshPage extends StatefulWidget {
  const RemoteDshPage({super.key, required this.url});

  final String url;

  @override
  State<RemoteDshPage> createState() => _RemoteDshPageState();
}

class _RemoteDshPageState extends State<RemoteDshPage> {
  static int _seq = 0;
  late final String _viewType = 'feiyu-dsh-${_seq++}';

  @override
  void initState() {
    super.initState();
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      return html.IFrameElement()
        ..src = widget.url
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..setAttribute('allow', 'clipboard-write; fullscreen');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1114),
      appBar: AppBar(title: const Text('电脑上的 DSH')),
      body: HtmlElementView(viewType: _viewType),
    );
  }
}
