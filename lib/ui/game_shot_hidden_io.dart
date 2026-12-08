/// 安卓/桌面：没有「看不见的 WebView」这回事。
///
/// WebView 必须挂在窗口上才会真正渲染，挪到屏幕外会被系统节流甚至不画，
/// 截出来就是黑的。所以这里返回 null，交给调用方弹出那个临时的截图页
/// （它已经把画面盖住了，只留一个「他在看…」的提示条）。
library;

import 'dart:typed_data';

Future<Uint8List?> captureHidden(String pageHtml) async => null;
