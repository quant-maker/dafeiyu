// Web 上没有文件系统：设置还是走 localStorage（shared_preferences_web）。
import 'settings_file.dart';

Future<String?> readSettingsJson() async => null;

Future<SettingsWriteResult> writeSettingsJson(String json) async =>
    const SettingsWriteResult(SettingsStore.none, 'Web 上没有文件系统');
