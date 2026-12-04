/// 后台截图：web 端真的看不见（压在界面下面的 iframe），安卓端退回到临时页面。
///
/// 条件导入判断的是 `dart.library.html` 而不是 `dart.library.io`：
/// 打 wasm 时 io 和 html 都不存在，默认分支必须给一个能编译的文件（io 那个），
/// 否则会拿 web 实现去编译 wasm，直接报 dart:html 不可用。
library;

export 'game_shot_hidden_io.dart'
    if (dart.library.html) 'game_shot_hidden_web.dart';
