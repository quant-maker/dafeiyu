// Web 上没有文件系统：设置和历史还是走 localStorage（shared_preferences_web）。
import 'settings_file.dart';

Future<String?> readNamedJson(String name) async => null;

Future<SettingsWriteResult> writeNamedJson(String name, String json) async =>
    const SettingsWriteResult(SettingsStore.none, 'Web 上没有文件系统');

Future<String?> readSettingsJson() => readNamedJson('settings.json');

Future<SettingsWriteResult> writeSettingsJson(String json) =>
    writeNamedJson('settings.json', json);
