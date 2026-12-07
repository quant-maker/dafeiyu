/// Web stub: no on-device synthesis here.
class LocalTtsImpl {
  static Future<LocalTtsImpl> create({String model = 'kokoro'}) async => LocalTtsImpl();

  /// Kept in sync with the native implementation so the UI can list voices.
  static const voices = <int, String>{
    45: '小贝（女）',
    46: '小妮（女）',
    47: '小小（女）',
    48: '小艺（女）',
    49: '云间（男）',
    50: '云希（男）',
    51: '云夏（男）',
    52: '云扬（男）',
  };

  /// 和原生实现同步：界面用它算「约 N MB」，浏览器里没有模型就是 0。
  static Future<int> downloadBytes({String model = 'kokoro'}) async => 0;

  Future<bool> get ready async => false;

  /// 模型齐了没有（ZipVoice 还要单独判断有没有参考音）。
  Future<bool> get modelsReady async => false;

  Future<String> get referenceText async => '';

  Future<void> setReference(String wavPath) async {
    throw UnsupportedError('浏览器里没有端侧语音合成');
  }

  Future<void> download({void Function(double progress)? onProgress}) async {
    throw UnsupportedError('浏览器里没有端侧语音合成');
  }

  Future<bool> speak(
    String text, {
    int sid = 47,
    double speed = 1.0,
    bool awaitCompletion = false,
  }) async => false;

  Future<void> stop() async {}
}
