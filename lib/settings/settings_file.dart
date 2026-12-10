// 设置的第二份家：一个 JSON 文件。
//
// shared_preferences 在安卓上走 Pigeon 通道，偶尔会整条断掉
// （`PlatformException(channel-error ... SharedPreferencesApi.getAll)`），
// 断的时候主人填的地址、Key、人设就全写不进去——0.70 那次"存不上"就是它。
// 所以设置以文件为准（App 私有目录），prefs 只当兼容用的副本：
// 文件写得进去就算保存成功，通道断不断都不影响主人。
export 'settings_file_io.dart'
    if (dart.library.html) 'settings_file_web.dart';
