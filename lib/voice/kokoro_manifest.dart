/// Kokoro 语音模型的文件清单（随包带，不打接口）。
///
/// 为什么要单独一个文件：这份清单的解析和排序是纯逻辑，能单独测；
/// 而 `local_tts_io.dart` 拖着一堆插件（sherpa、audioplayers），测试里不好碰。
library;

/// 一个要下载的文件。
class KokoroFile {
  const KokoroFile(this.name, this.size);

  final String name;
  final int size;
}

/// 整份清单。
class KokoroManifest {
  KokoroManifest(this.files, this.total);

  /// 从 JSON 解析。坏条目直接跳过，不因为一行脏数据整份废掉。
  factory KokoroManifest.fromJson(Map<String, dynamic> json) {
    final files = <KokoroFile>[];
    for (final entry in (json['files'] as List? ?? const <dynamic>[])) {
      if (entry is! Map) continue;
      final name = (entry['name'] ?? '').toString().trim();
      if (name.isEmpty) continue;
      final size = (entry['size'] as num?)?.toInt() ?? 0;
      if (size <= 0) continue;
      files.add(KokoroFile(name, size));
    }
    // 大文件先下：进度条先动起来，用户不容易以为卡死。
    files.sort((a, b) => b.size.compareTo(a.size));
    final total = files.fold<int>(0, (sum, f) => sum + f.size);
    return KokoroManifest(files, total);
  }

  final List<KokoroFile> files;
  final int total;

  /// 界面上写「约 N MB」用这个，别再手写死数字。
  int get megabytes => (total / 1048576).round();
}
