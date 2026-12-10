import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// `flutter test` 里没有插件、也不该往真实磁盘写：整个文件层直接短路，
/// 让测试仍旧走 SharedPreferences 的 mock（不然 channel 不回话，保存会卡住）。
bool get _inTest => Platform.environment['FLUTTER_TEST'] == 'true';

/// 设置文件放在 App 私有目录（安卓 `/data/user/0/app.moss.moss/files/moss/`），
/// 卸载才会没，清缓存不影响。
Future<File?> _settingsFile() async {
  final Directory base = await getApplicationSupportDirectory();
  final Directory dir =
      Directory('${base.path}${Platform.pathSeparator}moss');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return File('${dir.path}${Platform.pathSeparator}settings.json');
}

/// 读不到（没有文件、没权限、插件不在）都返回 null——调用方会退回去读 prefs。
Future<String?> readSettingsJson() async {
  if (_inTest) return null;
  try {
    final File? f = await _settingsFile();
    if (f == null || !await f.exists()) return null;
    final String raw = await f.readAsString();
    return raw.trim().isEmpty ? null : raw;
  } catch (_) {
    return null;
  }
}

/// 先写临时文件再改名：写到一半被杀掉也不会留下半截 JSON。
Future<bool> writeSettingsJson(String json) async {
  if (_inTest) return false;
  try {
    final File? f = await _settingsFile();
    if (f == null) return false;
    final File tmp = File('${f.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(f.path);
    return true;
  } catch (_) {
    return false;
  }
}
