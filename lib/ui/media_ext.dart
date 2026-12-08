import 'dart:typed_data';

/// 从文件头认格式。图片和视频都过这里——扩展名错了，安卓相册会把文件当坏图。
///
/// 认不出的返回 `bin`：至少存下来能改名，总比瞎猜一个 `.png` 强。
String sniffMediaExt(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'png';
  }
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return 'jpg';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'webp';
  }
  if (bytes.length >= 6 && String.fromCharCodes(bytes.sublist(0, 3)) == 'GIF') {
    return 'gif';
  }
  if (bytes.length >= 12 && String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp') {
    // mp4 / mov / m4v 都是 ISO-BMFF
    return 'mp4';
  }
  if (bytes.length >= 4 &&
      bytes[0] == 0x1A &&
      bytes[1] == 0x45 &&
      bytes[2] == 0xDF &&
      bytes[3] == 0xA3) {
    return 'webm';
  }
  return 'bin';
}

/// 图片算 image，视频算 video，其余按 image 处理（相册只收这两类）。
bool isVideoExt(String ext) => ext == 'mp4' || ext == 'mov' || ext == 'webm';

/// 存盘用的文件名：`moss_<时间戳>.<ext>`。
String mediaFileName(String ext, {String prefix = 'moss', DateTime? now}) {
  final int ts = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final String safe = ext.trim().isEmpty ? 'bin' : ext.trim().toLowerCase();
  return '${prefix}_$ts.$safe';
}
