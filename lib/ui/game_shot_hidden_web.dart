// ignore_for_file: deprecated_member_use
/// 网页版：先试「后台」渲染——iframe 挂在可视区里、但压在应用画布下面
/// （z-index:-1，指针穿透），用户看不到任何跳转。
///
/// 为什么不放屏幕外：浏览器会把屏外的 iframe 降到最低优先级，WebGL 不合成、
/// rAF 被暂停，`toDataURL` 拿到的是空白。压在下面则仍在视口内，照常渲染。
///
/// 这条路不一定成（不同浏览器策略不同），失败就返回 null，
/// 由调用方退回到那个盖住画面的临时页。
library;

// ignore: avoid_web_libraries_in_flutter
import 'dart:async';
// ignore: avoid_web_libraries_in_flutter
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

import '../companion/game.dart';
import '../companion/shot_bridge.dart';

Future<Uint8List?> captureHidden(String pageHtml) async {
  final Completer<Uint8List?> done = Completer<Uint8List?>();
  StreamSubscription<html.MessageEvent>? sub;
  html.IFrameElement? frame;

  try {
    frame = html.IFrameElement()
      ..style.position = 'fixed'
      ..style.left = '0'
      ..style.top = '0'
      ..style.width = '900px'
      ..style.height = '900px'
      ..style.border = 'none'
      ..style.zIndex = '-1'
      ..style.pointerEvents = 'none'
      ..setAttribute('allow', 'autoplay; fullscreen; gamepad; pointer-lock')
      ..setAttribute('sandbox', 'allow-scripts allow-pointer-lock allow-popups')
      ..srcdoc = Game.defaultStyle + pageHtml + kShotScript;
    html.document.body!.append(frame);

    sub = html.window.onMessage.listen((html.MessageEvent e) {
      final Object? raw = e.data;
      if (raw is! String) return;
      try {
        final Map<String, dynamic> msg =
            (jsonDecode(raw) as Map).cast<String, dynamic>();
        if (msg['feiyu'] == 'shot' && !done.isCompleted) {
          done.complete(decodeShotData((msg['data'] ?? '').toString()));
        }
      } catch (_) {
        // 别人发的消息，不管
      }
    });

    // 场景要建起来：环境贴图、首帧。给不够就退回去走那条确定的慢路。
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    for (int i = 0; i < 6 && !done.isCompleted; i++) {
      try {
        frame.contentWindow?.postMessage(<String, String>{'feiyu': 'shoot'}, '*');
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (!done.isCompleted) done.complete(null);
    return await done.future;
  } finally {
    await sub?.cancel();
    frame?.remove();
  }
}
