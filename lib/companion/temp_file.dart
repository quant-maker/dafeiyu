/// 删掉一个临时文件。web 上没有文件系统，用 `dart:io` 会直接编译不过。
library;

export 'temp_file_io.dart' if (dart.library.html) 'temp_file_web.dart';
