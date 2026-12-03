/// 游戏渲染的统一入口：web 用 iframe，安卓用 WebView。
library;

export 'game_frame_io.dart' if (dart.library.html) 'game_frame_web.dart';
