// 设置的第二份家：一个 JSON 文件。
//
// shared_preferences 在安卓上走 Pigeon 通道，会整条断掉
// （`PlatformException(channel-error ... SharedPreferencesApi.getAll)`），
// 断的时候主人填的地址、Key、人设全写不进去。所以设置改存文件：
// **不经过任何平台插件**——路径从 `Directory.systemTemp` 推出来
// （安卓：`/data/user/0/<包名>/cache` → 上一层就是私有数据目录），
// 插件全挂了也照样能写。
//
// 权限这件事说清楚：写的是 App 自己的私有目录，**安卓不需要任何存储权限**。
// 真写不进去，多半是系统把 App 关进了"受限"名单，或者目录被清成了只读。
library;

export 'settings_file_io.dart'
    if (dart.library.html) 'settings_file_web.dart';

/// 这份设置存到了哪一层。
enum SettingsStore {
  /// 私有数据目录：重启、更新都在。
  data,

  /// 缓存目录：现在在，系统清缓存会没。
  cache,

  /// 哪儿都写不进：只在这次运行里有效。
  none,
}

/// 写盘结果。失败时带着每一层的原因，设置页的「详情」直接显示这个。
class SettingsWriteResult {
  const SettingsWriteResult(this.store, [this.detail = '']);

  final SettingsStore store;
  final String detail;

  bool get ok => store != SettingsStore.none;
}

