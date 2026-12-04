// ignore_for_file: deprecated_member_use
/// 网页版：直接接浏览器的粘贴事件。
///
/// 截图 → Ctrl+V 是最顺的手，之前只能点「+」选文件，等于逼人把图存一遍。
library;

// ignore: avoid_web_libraries_in_flutter
import 'dart:async';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

/// 监听整页粘贴，剪贴板里有图就交出来。返回取消函数。
void Function() listenClipboardImages(void Function(Uint8List bytes) onImage) {
  final StreamSubscription<html.Event> sub =
      html.document.onPaste.listen((html.Event e) async {
    final html.ClipboardEvent? ce = e as html.ClipboardEvent?;
    final html.DataTransfer? data = ce?.clipboardData;
    if (data == null) return;
    final List<html.File> files = data.files?.toList() ?? <html.File>[];
    html.File? image;
    if (files.isNotEmpty) {
      for (final html.File f in files) {
        if ((f.type).startsWith('image/')) {
          image = f;
          break;
        }
      }
    }
    if (image == null) return;
    final Uint8List bytes =
        await _readAsArrayBuffer(image).timeout(
      const Duration(seconds: 10),
      onTimeout: () => Uint8List(0),
    );
    if (bytes.isEmpty) return;
    onImage(bytes);
  });
  return () => sub.cancel();
}

Future<Uint8List> _readAsArrayBuffer(html.File file) {
  final Completer<Uint8List> done = Completer<Uint8List>();
  final html.FileReader reader = html.FileReader();
  reader.onLoad.listen((_) {
    final Object? result = reader.result;
    if (result is ByteBuffer) {
      done.complete(Uint8List.view(result));
    } else if (result is Uint8List) {
      done.complete(result);
    } else {
      done.complete(Uint8List(0));
    }
  });
  reader.onError.listen((_) => done.complete(Uint8List(0)));
  reader.readAsArrayBuffer(file);
  return done.future;
}

/// 网页上靠事件，不需要主动去读剪贴板。
Future<Uint8List?> readClipboardImage() async => null;

/// 网页版一定有粘贴能力。
const bool clipboardImageSupported = true;
