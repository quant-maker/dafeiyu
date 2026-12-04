/// 临时开一个满屏页面，让她「亲眼看一眼」自己写的东西，然后截一张图。
///
/// 为什么要开页面：three.js 要真的跑起来才有画面。web 走 iframe，安卓走 WebView，
/// 两条路都靠 `ShotBridge` 把画布要回来。
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../companion/shot_bridge.dart';
import 'game_frame.dart';

/// 打开作品、等渲染、截图、关掉。失败返回 null（前端没有 canvas 也会 null）。
Future<Uint8List?> captureGameHtml(NavigatorState nav, String html) {
  return nav.push<Uint8List?>(
    // 不要过渡动画：这一页存在的意义只是让 WebView 挂在窗口上，
    // 动画反而让它更显眼。
    PageRouteBuilder<Uint8List?>(
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (BuildContext context, Animation<double> a,
              Animation<double> b) =>
          _CapturePage(html: html),
    ),
  );
}

class _CapturePage extends StatefulWidget {
  const _CapturePage({required this.html});

  final String html;

  @override
  State<_CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<_CapturePage> {
  String _hint = '她在看自己的作品…';

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    // 一帧让 WebView/iframe 挂上去，再给渲染留点时间（首帧要建场景、烘环境贴图）。
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    if (!mounted) return;
    setState(() => _hint = '正在对准镜头…');
    Uint8List? shot = await ShotBridge.capture();
    if (shot == null) {
      // 有的页面慢，再等一轮
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      shot = await ShotBridge.capture();
    }
    if (!mounted) return;
    Navigator.of(context).pop(shot);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1114),
      body: Stack(
        children: <Widget>[
          // WebView 得挂在这儿才有画面；上面立刻盖一层不透明底，
          // 所以你看不到作品内容，只看到下面那个提示条。
          Positioned.fill(child: GameFrame(html: widget.html)),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[Color(0xFF101A20), Color(0xFF080D10)],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 28,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xCC0B1114),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFF22303A)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Text(_hint, style: const TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            top: 12,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('算了'),
            ),
          ),
        ],
      ),
    );
  }
}
