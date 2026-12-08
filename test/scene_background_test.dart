import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:moss/ui/media_ext.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('认格式', () {
    test('png / jpg / webp / mp4 的头都对得上', () {
      expect(sniffMediaExt(Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])), 'png');
      expect(sniffMediaExt(Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0, 0, 0])), 'jpg');
      final Uint8List webp = Uint8List.fromList(<int>[
        ...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits,
      ]);
      expect(sniffMediaExt(webp), 'webp');
      final Uint8List mp4 = Uint8List.fromList(<int>[
        0, 0, 0, 24, ...'ftypisom'.codeUnits,
      ]);
      expect(sniffMediaExt(mp4), 'mp4');
    });

    test('认不出的不硬猜成 png', () {
      expect(sniffMediaExt(Uint8List.fromList(<int>[1, 2, 3, 4])), 'bin');
    });

    test('视频和图片分开：相册那条路要用它决定放哪一格', () {
      expect(isVideoExt('mp4'), isTrue);
      expect(isVideoExt('webm'), isTrue);
      expect(isVideoExt('png'), isFalse);
      expect(isVideoExt('webp'), isFalse);
    });

    test('文件名带时间戳和正确的扩展名', () {
      final String name = mediaFileName('webp', prefix: 'moss', now: DateTime.fromMillisecondsSinceEpoch(1700000000000));
      expect(name, 'moss_1700000000000.webp');
      expect(mediaFileName('  PNG '), endsWith('.png'));
      expect(mediaFileName(''), endsWith('.bin'));
    });
  });

  group('背景', () {
    test('生成的背景存进设置、读回来还是同一张', () async {
      SharedPreferences.setMockInitialValues({});
      final Uint8List fakePng = Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
      final String data = base64Encode(fakePng);

      final Settings s = Settings(
        baseUrl: 'https://x/v1',
        apiKey: 'sk-test',
        model: 'm',
        persona: kPresetPersona,
        sceneImageData: data,
      );
      await s.save();

      final Settings back = await Settings.load();
      expect(back.sceneImageData, data);
      expect(base64Decode(back.sceneImageData), fakePng);
    });

    test('没有生成图时是空串，老存档里没有这个键也不炸', () async {
      SharedPreferences.setMockInitialValues({
        'moss.settings.v3': '{"sceneImage":"assets/scene/room.webp"}',
      });
      final Settings s = await Settings.load();
      expect(s.sceneImageData, isEmpty);
      expect(s.sceneImage, 'assets/scene/room.webp');
    });
  });
}
