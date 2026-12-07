import 'package:feiyu/voice/vad.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('静音开头不切段', () {
    final t = SpeechTail();
    for (var i = 0; i < 30; i++) {
      expect(t.addAmplitude(-60), isFalse);
    }
    expect(t.heardSpeech, isFalse);
  });

  test('说过话后静音够久才切段', () {
    final t = SpeechTail();
    expect(t.addAmplitude(-20), isFalse); // 有声音
    expect(t.heardSpeech, isTrue);
    // 5 个静音刻度还不够（阈值 6）
    for (var i = 0; i < 5; i++) {
      expect(t.addAmplitude(-55), isFalse);
    }
    expect(t.addAmplitude(-55), isTrue);
  });

  test('说话中间停顿不算说完：一有声音就清零', () {
    final t = SpeechTail();
    t.addAmplitude(-20);
    for (var i = 0; i < 4; i++) {
      t.addAmplitude(-55);
    }
    t.addAmplitude(-20); // 又开口
    for (var i = 0; i < 5; i++) {
      expect(t.addAmplitude(-55), isFalse);
    }
    expect(t.addAmplitude(-55), isTrue);
  });

  test('NaN/Infinity 当静音处理，不炸', () {
    final t = SpeechTail();
    t.addAmplitude(-20);
    for (var i = 0; i < 5; i++) {
      expect(t.addAmplitude(double.nan), isFalse);
    }
    expect(t.addAmplitude(double.negativeInfinity), isTrue);
  });
}
