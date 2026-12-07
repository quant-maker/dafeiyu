import 'dart:typed_data';

/// Web 上没有 ONNX Runtime（也没必要在浏览器里跑 4 倍超分），
/// 这里只留同名的壳，UI 逻辑不用分叉。
class UpscaleException implements Exception {
  UpscaleException(this.message);
  final String message;
  @override
  String toString() => message;
}

class UpscaleModel {
  static const String fileName = 'realesr-general-x4v3.onnx';
  static const String url = '';
  static const int approxBytes = 5000000;

  static Future<bool> ready() async => false;
  static Future<int> bytes() async => 0;
  static Future<void> download({void Function(double progress)? onProgress}) async {
    throw UpscaleException('这个平台还没接端侧超分');
  }

  static Future<void> remove() async {}
}

class ImageUpscaler {
  static Future<Uint8List> upscale(
    Uint8List bytes, {
    void Function(double progress, int done, int total)? onProgress,
  }) async {
    throw UpscaleException('这个平台还没接端侧超分，用电脑上的 ComfyUI 那套');
  }
}
