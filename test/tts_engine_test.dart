import 'dart:typed_data';

import 'package:feiyu/voice/tts_engine.dart';
import 'package:feiyu/voice/wav_parse.dart';
import 'package:flutter_test/flutter_test.dart';

/// 造一段单声道 16-bit PCM WAV。
Uint8List makeWav(List<int> pcm16, {int sampleRate = 16000, int channels = 1}) {
  final int dataLen = pcm16.length * 2;
  final b = BytesBuilder();
  void str(String s) => b.add(s.codeUnits);
  void u32(int v) =>
      b.add(Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.little));
  void u16(int v) =>
      b.add(Uint8List(2)..buffer.asByteData().setUint16(0, v, Endian.little));
  str('RIFF');
  u32(36 + dataLen);
  str('WAVEfmt ');
  u32(16);
  u16(1);
  u16(channels);
  u32(sampleRate);
  u32(sampleRate * channels * 2);
  u16(channels * 2);
  u16(16);
  str('data');
  u32(dataLen);
  for (final v in pcm16) {
    u16(v & 0xFFFF);
  }
  return b.toBytes();
}

void main() {
  group('wav 解析', () {
    test('16-bit 单声道：数值和时长都对', () {
      final wav = makeWav(<int>[0, 16384, -16384, 32767], sampleRate: 16000);
      final audio = parseWav(wav);
      expect(audio.channels, 1);
      expect(audio.sampleRate, 16000);
      expect(audio.samples.length, 4);
      expect(audio.samples[0], closeTo(0, 1e-6));
      expect(audio.samples[1], closeTo(0.5, 1e-3));
      expect(audio.samples[2], closeTo(-0.5, 1e-3));
      expect(audio.duration.inMilliseconds, lessThan(2));
    });

    test('双声道会混成单声道', () {
      // 左右各一帧：+0.5 / -0.5
      final wav = makeWav(<int>[16384, -16384], channels: 2);
      final audio = parseWav(wav);
      expect(audio.channels, 2);
      expect(audio.samples.length, 1);
      expect(audio.samples[0].abs(), lessThan(1e-3));
    });

    test('不是 WAV 就明确报错，不返回静音', () {
      expect(() => parseWav(Uint8List.fromList(List<int>.filled(64, 7))),
          throwsA(isA<WavFormatException>()));
      expect(() => parseWav(Uint8List(8)),
          throwsA(isA<WavFormatException>()));
    });
  });

  group('本机 TTS 型号', () {
    test('旧值/空值落到 Kokoro', () {
      expect(normalizeTtsModel(null), kTtsModelKokoro);
      expect(normalizeTtsModel(''), kTtsModelKokoro);
      expect(normalizeTtsModel('KOKORO'), kTtsModelKokoro);
      expect(normalizeTtsModel('some-old-engine'), kTtsModelKokoro);
      expect(normalizeTtsModel('ZipVoice'), kTtsModelZipVoice);
    });

    test('ZipVoice 的说明里写明授权风险', () {
      expect(ttsModelNote(kTtsModelZipVoice), contains('Emilia'));
      expect(ttsModelNote(kTtsModelZipVoice), contains('别放进公开'));
      expect(ttsModelNote(kTtsModelKokoro), contains('Apache'));
    });

    test('参考音时长区间', () {
      expect(refAudioLongEnough(const Duration(seconds: 2)), isFalse);
      expect(refAudioLongEnough(const Duration(seconds: 8)), isTrue);
      expect(refAudioLongEnough(const Duration(seconds: 20)), isFalse);
      expect(kZipVoiceRefSentence.contains('。'), isTrue);
    });
  });
}
