import 'dart:io';

import 'settings_file.dart';

/// `flutter test` 里没有插件、也不该往真实磁盘写：整个文件层直接短路，
/// 让测试仍旧走 SharedPreferences 的 mock（不然 channel 不回话，保存会卡住）。
bool get _inTest {
  try {
    return Platform.environment['FLUTTER_TEST'] == 'true';
  } catch (_) {
    return false;
  }
}

const String _fileName = 'settings.json';
const String _dirName = 'moss';

/// 候选目录，按"活得久"排：
///
/// 1. 私有数据目录。安卓上 `Directory.systemTemp` 是 `/data/user/0/<包名>/cache`，
///    上一层就是 `/data/user/0/<包名>`——App 自己的地盘，读写不要任何权限，
///    卸载才会没。**这条路不经过插件**，prefs/path_provider 全挂也照走。
/// 2. 缓存目录：系统清缓存会没，但总比丢掉强。
/// 3. 桌面上再兜一个用户数据目录（`%APPDATA%` / `$HOME`）和系统临时目录。
List<Directory> _candidates() {
  final List<Directory> out = <Directory>[];
  final String sep = Platform.pathSeparator;
  final bool sandboxed = Platform.isAndroid || Platform.isIOS;
  if (sandboxed) {
    try {
      final Directory tmp = Directory.systemTemp;
      out.add(Directory('${tmp.parent.path}$sep$_dirName'));
      out.add(Directory('${tmp.path}$sep$_dirName'));
    } catch (_) {
      // 连临时目录都问不出来，往下走桌面那套兜底。
    }
  }
  try {
    final String? home =
        Platform.environment['APPDATA'] ?? Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      out.add(Directory('$home$sep$_dirName'));
    }
  } catch (_) {}
  try {
    out.add(Directory('${Directory.systemTemp.path}$sep$_dirName'));
  } catch (_) {}
  return out;
}

/// 读一个具名 JSON 文件：按同样的目录顺序试一遍，第一个能读到的算数。
///
/// 对话历史也走这条路（0.77）：它以前只存在 SharedPreferences 里，
/// 那条通道一断，过几小时打开就是空对话。
Future<String?> readNamedJson(String name) async {
  if (_inTest) return null;
  for (final Directory dir in _candidates()) {
    try {
      final File f = File('${dir.path}${Platform.pathSeparator}$name');
      if (!await f.exists()) continue;
      final String raw = await f.readAsString();
      if (raw.trim().isNotEmpty) return raw;
    } catch (_) {
      continue;
    }
  }
  return null;
}

/// 读设置 JSON；没有文件时返回 null。
Future<String?> readSettingsJson() => readNamedJson(_fileName);

/// 写一个具名 JSON 文件；先写临时文件再改名，写到一半被杀掉也不会留下半截 JSON。
Future<SettingsWriteResult> writeNamedJson(String name, String json) async {
  if (_inTest) {
    return const SettingsWriteResult(SettingsStore.none, '测试环境不写盘');
  }
  final List<Directory> dirs = _candidates();
  final bool sandboxed = Platform.isAndroid || Platform.isIOS;
  final List<String> failures = <String>[];
  for (int i = 0; i < dirs.length; i++) {
    final Directory dir = dirs[i];
    try {
      if (!await dir.exists()) await dir.create(recursive: true);
      final File f = File('${dir.path}${Platform.pathSeparator}$name');
      final File tmp = File('${f.path}.tmp');
      await tmp.writeAsString(json, flush: true);
      await tmp.rename(f.path);
      // 安卓/iOS 上第 0 层是私有数据目录，第 1 层是缓存；
      // 桌面没有沙箱，写进用户目录都算持久。
      final SettingsStore store = sandboxed && i > 0
          ? SettingsStore.cache
          : SettingsStore.data;
      return SettingsWriteResult(store, f.path);
    } catch (e) {
      failures.add('${dir.path}: $e');
    }
  }
  return SettingsWriteResult(SettingsStore.none, failures.join('；'));
}

/// 写设置 JSON。
Future<SettingsWriteResult> writeSettingsJson(String json) =>
    writeNamedJson(_fileName, json);
