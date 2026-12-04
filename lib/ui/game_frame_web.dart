// ignore_for_file: deprecated_member_use
/// web 上渲染她写的 HTML：一个 sandbox iframe。
///
/// 用 iframe 而不是把 HTML 插进页面，是为了让游戏自己的 CSS/JS 关在框里：
/// 她写的 `body{background:black}` 不会把大肥鱼的界面一起刷黑。
library;

// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
// ignore: avoid_web_libraries_in_flutter
import 'dart:ui_web' as ui_web;

import 'dart:convert';

import 'package:flutter/material.dart';

import '../companion/game.dart';
import '../companion/shot_bridge.dart';

class GameFrame extends StatefulWidget {
  const GameFrame({super.key, required this.html});

  final String html;

  @override
  State<GameFrame> createState() => _GameFrameState();
}

class _GameFrameState extends State<GameFrame> {
  static int _seq = 0;
  late final String _viewType = 'feiyu-game-${_seq++}';

  static html.IFrameElement? _current;
  static bool _listening = false;

  @override
  void initState() {
    super.initState();
    _mount();
  }

  @override
  void didUpdateWidget(GameFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) _mount();
  }

  @override
  void dispose() {
    if (identical(_current, _lastFrame)) _current = null;
    super.dispose();
  }

  html.IFrameElement? _lastFrame;

  static final Set<String> _mounted = <String>{};

  void _listen() {
    if (_listening) return;
    _listening = true;
    // 子页面沙盒化以后仍能 postMessage 回来；只认自己这一种消息。
    html.window.onMessage.listen((html.MessageEvent e) {
      final Object? raw = e.data;
      if (raw is! String) return;
      try {
        final Map<String, dynamic> msg =
            (jsonDecode(raw) as Map).cast<String, dynamic>();
        if (msg['feiyu'] == 'shot') {
          ShotBridge.deliver((msg['data'] ?? '').toString());
        }
      } catch (_) {
        // 别的窗口发来的消息，不管
      }
    });
  }

  void _mount() {
    final String doc = Game.defaultStyle + widget.html + kShotScript;
    _listen();
    // 同一个 viewType 不能注册两次：注册过就只更新 iframe 里的内容。
    if (_mounted.contains(_viewType)) {
      final html.IFrameElement? el =
          html.document.getElementById(_viewType) as html.IFrameElement?;
      el?.srcdoc = doc;
      _lastFrame = el;
      _bind(el);
      return;
    }
    _mounted.add(_viewType);
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final html.IFrameElement el = html.IFrameElement()
        ..id = _viewType
        ..srcdoc = doc
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        // autoplay：进去那一下要出声（游戏自己的音效是 WebAudio 现场合成的）
        // fullscreen：内置的射击游戏有个全屏键，不给权限点下去没反应
        ..setAttribute('allow', 'autoplay; fullscreen; gamepad; pointer-lock')
        ..setAttribute('allowfullscreen', 'true')
        ..setAttribute('sandbox', 'allow-scripts allow-pointer-lock allow-popups');
      _lastFrame = el;
      _bind(el);
      return el;
    });
  }

  void _bind(html.IFrameElement? el) {
    _current = el;
    ShotBridge.registerShooter(() async {
      el?.contentWindow?.postMessage({'feiyu': 'shoot'}, '*');
    });
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
