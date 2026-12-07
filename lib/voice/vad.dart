/// 通话里「这句话说完了没有」——纯逻辑，好测。
///
/// 为什么不用系统语音识别：国产 ROM 经常没有中文识别服务，或者需要联网
/// 下载语音包。表现出来就是「打电话」一按就报错，或者卡在「在听」不动。
/// 改成自己录音 + 数振幅，能用的条件只剩「能录音」这一条。
library;

class SpeechTail {
  SpeechTail({
    this.speechAboveDb = -38,
    this.silenceTicksToCut = 6,
    this.ticksPerSilenceUnit = 1,
  });

  /// 判定「这是人在说话」的振幅下限（dBFS，越接近 0 越响）。
  final double speechAboveDb;

  /// 连续多少个静音刻度算说完了（配合 200ms 一采，6 个≈1.2 秒）。
  final int silenceTicksToCut;

  /// 每个刻度代表几份静音（用于非 200ms 的采样间隔）。
  final int ticksPerSilenceUnit;

  int _silence = 0;
  bool _heard = false;

  bool get heardSpeech => _heard;

  void reset() {
    _silence = 0;
    _heard = false;
  }

  /// 喂一帧振幅。返回 true 表示「该切段了」。
  bool addAmplitude(double db) {
    final double level = db.isFinite ? db : -60;
    if (level > speechAboveDb) {
      _heard = true;
      _silence = 0;
      return false;
    }
    // 还没听到人声就不计数：静音开头不该立刻切段。
    if (!_heard) return false;
    _silence += ticksPerSilenceUnit;
    return _silence >= silenceTicksToCut;
  }
}
