import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'settings_file.dart';

/// 模型缓存目录（超分模型、语音模型、导出文件）。
///
/// 以前直接用 `path_provider` 的 support 目录——那条插件通道一断就抛，
/// 模型"下好了却放不进去"，语音和超分整块不可用，界面上只看到一句失败。
/// 现在：老位置已经有东西就继续用（别让人重下 200 MB），
/// 否则落到和设置/历史同一套的 App 私有目录。
Future<Directory> modelDir(String sub) async {
  try {
    final Directory old = Directory(
      '${(await getApplicationSupportDirectory()).path}$_sep$sub',
    );
    if (await old.exists()) return old;
  } catch (_) {
    // 通道不通，走下面
  }
  final Directory? base = await primaryStoreDir();
  if (base != null) {
    final Directory dir = Directory('${base.path}$_sep$sub');
    await dir.create(recursive: true);
    return dir;
  }
  // 两个都不行：让它抛，调用方会把原因告诉主人。
  final Directory dir = Directory(
    '${(await getApplicationSupportDirectory()).path}$_sep$sub',
  );
  await dir.create(recursive: true);
  return dir;
}

String get _sep => Platform.pathSeparator;
