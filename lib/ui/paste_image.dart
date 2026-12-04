/// 从剪贴板拿图：web 走粘贴事件，安卓走原生通道。
library;

export 'paste_image_io.dart' if (dart.library.html) 'paste_image_web.dart';
