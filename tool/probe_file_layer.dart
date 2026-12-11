import 'dart:io';

import 'package:moss/settings/settings_file_io.dart';
import 'package:moss/settings/settings_file.dart';

Future<void> main() async {
  stdout.writeln('systemTemp = ${Directory.systemTemp.path}');
  final w = await writeNamedJson('probe-history.json', '["a","b"]');
  stdout.writeln('write -> ok=${w.ok} store=${w.store} detail=${w.detail}');
  final r = await readNamedJson('probe-history.json');
  stdout.writeln('read  -> ${r ?? "(null)"}');
  final missing = await readNamedJson('definitely-missing.json');
  stdout.writeln('missing -> ${missing ?? "(null)"}');
  // 覆盖写：先写过一份，再写第二份，读回来必须是第二份。
  await writeNamedJson('probe-history.json', '["c"]');
  stdout.writeln('overwrite -> ${await readNamedJson('probe-history.json')}');
  for (final c in <String>[
    '${Directory.systemTemp.parent.path}${Platform.pathSeparator}moss',
    '${Directory.systemTemp.path}${Platform.pathSeparator}moss',
  ]) {
    final f = File('$c${Platform.pathSeparator}probe-history.json');
    stdout.writeln('candidate $c exists=${await f.exists()}');
  }
}
