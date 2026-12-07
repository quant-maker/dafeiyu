/// 安卓/桌面：用 WebView 打开电脑上的 DSH 网页。
library;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class RemoteDshPage extends StatefulWidget {
  const RemoteDshPage({super.key, required this.url});

  final String url;

  @override
  State<RemoteDshPage> createState() => _RemoteDshPageState();
}

class _RemoteDshPageState extends State<RemoteDshPage> {
  late final WebViewController _controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(const Color(0xFF0B1114));

  @override
  void initState() {
    super.initState();
    _controller.loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1114),
      appBar: AppBar(
        title: const Text('电脑上的 DSH'),
        actions: <Widget>[
          IconButton(
            tooltip: '重新加载',
            icon: const Icon(Icons.refresh),
            onPressed: () => _controller.reload(),
          ),
        ],
      ),
      body: WebViewWidget(controller: _controller),
    );
  }
}
