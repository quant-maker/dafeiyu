/// 让她看见自己做出来的东西。
///
/// 问题的根：她写完 three.js/HTML 就交了，屏幕上是什么样她不知道，只能等主人说丑。
/// 这里把「截图」做成一条通道：
///
/// 1. 给她打开的那个页面尾部塞一小段脚本（`kShotScript`）
///      · web：监听父窗口的 postMessage，把 `canvas.toDataURL()` 递回去
///      · 安卓：暴露 `window.__feiyuShot()`，Dart 侧用 runJavaScript 取
/// 2. 父窗口这边统一走 `ShotBridge.capture()`，等一个 Future
///
/// 沙盒拦的是跨源 DOM 读取，postMessage 不拦；画布没有跨源纹理，所以
/// `toDataURL` 也不会被污染。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// 注入到作品页尾部的截图脚本。
const String kShotScript = '''
<script>
(function(){
  function grab(){
    try{
      var c=document.querySelector('canvas');
      if(!c) return '';
      return c.toDataURL('image/png');
    }catch(e){ return ''; }
  }
  window.__feiyuShot = grab;
  addEventListener('message', function(e){
    var d=e.data;
    if(d && d.feiyu === 'shoot'){
      // 立刻截，不套 setTimeout：截图前调用方已经等了近两秒（见 game_capture），
      // 再拖一层定时器只会让「子框架里定时器不跑」的环境（无头浏览器、
      // 后台节流的 WebView）永远等不到图。
      // 传 JSON 字符串而不是对象：dart2js 里 JS 对象不是 Map，字符串最稳。
      parent.postMessage(JSON.stringify({feiyu:'shot', data:grab()}), '*');
    }
  });
})();
</script>
''';

/// 把 dataURL（`data:image/png;base64,...`）或者裸 base64 解成字节。
Uint8List? decodeShotData(String raw) {
  String s = raw.trim();
  if (s.length >= 2 && s.startsWith('"') && s.endsWith('"')) {
    try {
      s = jsonDecode(s) as String;
    } catch (_) {
      s = s.substring(1, s.length - 1);
    }
  }
  if (s.startsWith('data:')) {
    final int comma = s.indexOf(',');
    if (comma < 0) return null;
    s = s.substring(comma + 1);
  }
  if (s.length < 64) return null;
  try {
    return base64Decode(s);
  } catch (_) {
    return null;
  }
}

/// 当前这棵树上那一个渲染器与 Dart 之间的桥。
class ShotBridge {
  ShotBridge._();

  static Future<void> Function()? _shoot;
  static Completer<Uint8List?>? _pending;

  /// web / 安卓两套实现各自注册进来。
  static void registerShooter(Future<void> Function() shoot) => _shoot = shoot;

  static void unregisterShooter() => _shoot = null;

  /// 子页面把 dataURL 递回来。
  static void deliver(String dataUrl) {
    final Uint8List? bytes = decodeShotData(dataUrl);
    final Completer<Uint8List?>? c = _pending;
    if (c != null && !c.isCompleted) c.complete(bytes);
  }

  static void fail([String? reason]) {
    final Completer<Uint8List?>? c = _pending;
    if (c != null && !c.isCompleted) c.complete(null);
  }

  /// 请当前页面截一张。没有注册的渲染器就返回 null。
  static Future<Uint8List?> capture(
      {Duration timeout = const Duration(seconds: 12)}) async {
    final Future<void> Function()? shoot = _shoot;
    if (shoot == null) return null;
    final Completer<Uint8List?> c = Completer<Uint8List?>();
    _pending = c;
    try {
      await shoot();
    } catch (_) {
      if (!c.isCompleted) c.complete(null);
    }
    final Uint8List? out = await c.future.timeout(timeout, onTimeout: () => null);
    _pending = null;
    return out;
  }
}
