/// Web 上没有文件系统：设置还是走 localStorage（shared_preferences_web）。
Future<String?> readSettingsJson() async => null;

Future<bool> writeSettingsJson(String json) async => false;
