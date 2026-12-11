import 'dart:io';

import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

import '../settings/settings_file.dart';
import 'db.dart';

/// 手机/桌面：真正的 SQLite 文件，后台 isolate 里跑，不卡 UI。
///
/// 0.79.0 起**不再只靠 path_provider**：那条插件通道和 prefs 是同一个病根，
/// 断了之后 `getApplicationSupportDirectory()` 直接抛，记忆库打不开，
/// 而这里以前只有一句 `debugPrint`——主人看到的是"它什么都不记得"。
/// 现在目录和设置/历史/作品同一套（App 私有目录，不经过任何插件），
/// path_provider 只在文件层也失败时当最后的兜底。
Future<MemoryDb> openMemoryDb() async {
  const String fileName = 'moss_memory.sqlite';

  File? legacy;
  try {
    final Directory dir = await getApplicationSupportDirectory();
    legacy = File('${dir.path}${Platform.pathSeparator}$fileName');
  } catch (_) {
    legacy = null;
  }

  final Directory? dir = await primaryStoreDir();
  if (dir != null) {
    final File target = File('${dir.path}${Platform.pathSeparator}$fileName');
    // 老位置有库、新位置还没有：复制一份过来，别让记忆凭空消失。
    try {
      if (!await target.exists() &&
          legacy != null &&
          await legacy.exists()) {
        await target.parent.create(recursive: true);
        await legacy.copy(target.path);
      }
    } catch (_) {}
    return MemoryDb(NativeDatabase.createInBackground(target));
  }

  if (legacy != null) {
    return MemoryDb(NativeDatabase.createInBackground(legacy));
  }
  throw StateError('这台机器上找不到能写进记忆的目录');
}
