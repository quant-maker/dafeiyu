import 'dart:io';

/// 删掉临时录音。失败就失败——系统迟早会清掉临时目录。
Future<void> deleteTempFile(String path) async {
  try {
    final File f = File(path);
    if (await f.exists()) await f.delete();
  } catch (_) {}
}
