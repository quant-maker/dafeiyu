// Web 上没有文件系统：设置和历史还是走 localStorage（shared_preferences_web）。
import 'settings_file.dart';

Future<String?> readNamedJson(String name) async => null;

Future<SettingsWriteResult> writeNamedJson(String name, String json) async =>
    const SettingsWriteResult(SettingsStore.none, 'Web 上没有文件系统');

Future<String?> readSettingsJson() => readNamedJson('settings.json');

Future<SettingsWriteResult> writeSettingsJson(String json) =>
    writeNamedJson('settings.json', json);

/// Web 上没有目录可列，体检只说明这一件事。
Future<List<String>> probeNamedJson(String name) async =>
    const <String>['Web 端没有文件系统：设置和历史都在浏览器 localStorage 里'];

/// Web 上没有文件系统，记忆库走 drift 的 web 实现。
Future<Object?> primaryStoreDir() async => null;
