/// 读一个 PCM WAV 成 Float32 采样。
///
/// ZipVoice 要的是「参考音的 float32 采样 + 采样率」，而我们的录音器落盘的是
/// WAV。这里只解析我们真正会遇到的形式（PCM 8/16/24/32 bit、单/双声道），
/// 别的明确报错，别悄悄出一段静音让人以为模型坏了。
library;

import 'dart:typed_data';

class WavAudio {
  const WavAudio({
    required this.samples,
    required this.sampleRate,
    required this.channels,
  });

  /// 单声道、[-1, 1]。
  final Float32List samples;
  final int sampleRate;
  final int channels;

  Duration get duration => Duration(
        microseconds:
            sampleRate == 0 ? 0 : (samples.length * 1000000 / sampleRate).round(),
      );
}

class WavFormatException implements Exception {
  WavFormatException(this.message);
  final String message;
  @override
  String toString() => 'WavFormatException: $message';
}

int _u16(Uint8List b, int o) => b[o] | (b[o + 1] << 8);

int _u32(Uint8List b, int o) =>
    b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

WavAudio parseWav(Uint8List bytes) {
  if (bytes.length < 44) throw WavFormatException('文件太短');
  if (String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
    throw WavFormatException('不是 RIFF/WAVE');
  }

  int pos = 12;
  int format = 0;
  int channels = 0;
  int sampleRate = 0;
  int bits = 0;
  int dataOffset = -1;
  int dataLength = 0;

  while (pos + 8 <= bytes.length) {
    final String id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final int size = _u32(bytes, pos + 4);
    final int body = pos + 8;
    if (body + size > bytes.length && id != 'data') {
      // 有些录音器把 size 写错；非数据块读不到就停。
      break;
    }
    if (id == 'fmt ') {
      if (size < 16) throw WavFormatException('fmt 块太短');
      format = _u16(bytes, body);
      channels = _u16(bytes, body + 2);
      sampleRate = _u32(bytes, body + 4);
      bits = _u16(bytes, body + 14);
    } else if (id == 'data') {
      dataOffset = body;
      dataLength = size;
      if (dataOffset + dataLength > bytes.length) {
        dataLength = bytes.length - dataOffset;
      }
      break;
    }
    pos = body + size + (size.isOdd ? 1 : 0);
  }

  if (dataOffset < 0) throw WavFormatException('没有 data 块');
  if (channels <= 0) throw WavFormatException('声道数是 0');
  if (sampleRate <= 0) throw WavFormatException('采样率是 0');
  // format 1 = PCM；3 = IEEE float；0xFFFE = extensible（按位深猜）。
  if (format != 1 && format != 3 && format != 0xFFFE) {
    throw WavFormatException('不支持的编码 format=$format');
  }

  final int bytesPerSample = bits ~/ 8;
  if (bytesPerSample <= 0) throw WavFormatException('位深是 0');

  final int frames = dataLength ~/ (bytesPerSample * channels);
  final Float32List out = Float32List(frames);
  final ByteData bd = ByteData.sublistView(bytes);
  for (var i = 0; i < frames; i++) {
    double sum = 0;
    for (var c = 0; c < channels; c++) {
      final int o = dataOffset + (i * channels + c) * bytesPerSample;
      double v;
      switch (bits) {
        case 8:
          v = (bytes[o] - 128) / 128.0;
        case 16:
          v = bd.getInt16(o, Endian.little) / 32768.0;
        case 24:
          final int raw =
              bytes[o] | (bytes[o + 1] << 8) | (bytes[o + 2] << 16);
          final int signed = raw & 0x800000 != 0 ? raw - 0x1000000 : raw;
          v = signed / 8388608.0;
        case 32:
          v = format == 3
              ? bd.getFloat32(o, Endian.little)
              : bd.getInt32(o, Endian.little) / 2147483648.0;
        default:
          throw WavFormatException('不支持的位深 $bits');
      }
      sum += v;
    }
    out[i] = sum / channels;
  }
  return WavAudio(samples: out, sampleRate: sampleRate, channels: channels);
}
