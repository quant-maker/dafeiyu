import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';

import '../settings/model_dirs_io.dart';
import 'media_ext.dart';

import 'dart:io';

/// 把图片 / 视频存到手机相册，或者桌面系统的「下载」目录。
///
/// 返回一句给人看的结果：手机上相册里就是文件本身，所以只说"已存进相册"；
/// 桌面上给绝对路径，省得他找。失败抛异常，调用方负责提示。
Future<String?> saveMediaBytes(
  Uint8List bytes, {
  String? ext,
  String prefix = 'moss',
}) async {
  final String kind = ext ?? sniffMediaExt(bytes);
  final String name = mediaFileName(kind, prefix: prefix);

  // 安卓 / iOS：进相册。相册不认"随便一个文件"，所以要区分图片和视频。
  if (Platform.isAndroid || Platform.isIOS) {
    if (!await Gal.hasAccess()) {
      final bool granted = await Gal.requestAccess();
      if (!granted) throw StateError('没有相册权限');
    }
    if (isVideoExt(kind)) {
      final dir = await modelDir('share-tmp');
      final File tmp = File('${dir.path}/$name');
      await tmp.writeAsBytes(bytes, flush: true);
      await Gal.putVideo(tmp.path);
      unawaitedDelete(tmp);
    } else {
      await Gal.putImageBytes(bytes, name: name);
    }
    return '已存进相册';
  }

  // 桌面：下载目录能写就写那里（Finder 里一眼能看到）。
  Directory? target;
  try {
    target = await getDownloadsDirectory();
  } catch (_) {
    target = null;
  }
  target ??= await modelDir('downloads');
  final File file = File('${target.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  return '已保存：${file.path}';
}

/// 临时文件删掉就行，不用等它。
void unawaitedDelete(File file) {
  file.delete().catchError((Object _) => file);
}
