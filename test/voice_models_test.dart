import 'dart:convert';
import 'dart:io';

import 'package:feiyu/voice/hosts.dart';
import 'package:feiyu/voice/kokoro_manifest.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('模型主机清单', () {
    test('地址拼得对，别把斜杠拼重', () {
      expect(
        modelFileUrl('https://hf-mirror.com', 'a/b', 'tokens.txt'),
        'https://hf-mirror.com/a/b/resolve/main/tokens.txt',
      );
      expect(
        modelFileUrl('https://huggingface.co/', 'a/b', 'model.int8.onnx'),
        'https://huggingface.co/a/b/resolve/main/model.int8.onnx',
      );
    });

    test('第一台挂了就换下一台，成功后记住它', () async {
      final pool = HostPool('r/x', hosts: <String>['https://dead', 'https://alive']);
      final tried = <String>[];
      final result = await pool.run((host) async {
        tried.add(host);
        if (host == 'https://dead') throw Exception('连接超时');
        return 'ok';
      });
      expect(result, 'ok');
      expect(tried, <String>['https://dead', 'https://alive']);
      expect(pool.preferred, 'https://alive');

      // 下次先试上次成功的那台
      tried.clear();
      await pool.run((host) async {
        tried.add(host);
        return 'ok';
      });
      expect(tried, <String>['https://alive']);
    });

    test('全都不通时，把每台的错因摊出来', () async {
      final pool = HostPool('r/x', hosts: <String>['https://a', 'https://b']);
      Object? error;
      try {
        await pool.run<void>((host) async => throw Exception('HTTP 308'));
      } catch (e) {
        error = e;
      }
      expect(error, isA<ModelDownloadException>());
      final text = error.toString();
      expect(text, contains('2 条线路'));
      expect(text, contains('a：HTTP 308'));
      expect(text, contains('b：HTTP 308'));
    });
  });

  group('Kokoro 清单', () {
    test('大文件排在前面，总量算对', () {
      final m = KokoroManifest.fromJson(<String, dynamic>{
        'files': <dynamic>[
          {'name': 'tokens.txt', 'size': 1111},
          {'name': 'model.int8.onnx', 'size': 114203914},
        ],
      });
      expect(m.files.first.name, 'model.int8.onnx');
      expect(m.total, 114205025);
      expect(m.megabytes, 109);
    });

    test('坏条目跳过，不让一行脏数据废掉整份清单', () {
      final m = KokoroManifest.fromJson(<String, dynamic>{
        'files': <dynamic>[
          {'name': '', 'size': 10},
          {'size': 10},
          {'name': 'zero.bin', 'size': 0},
          'not a map',
          {'name': 'ok.bin', 'size': 5},
        ],
      });
      expect(m.files.map((f) => f.name), <String>['ok.bin']);
      expect(m.total, 5);
    });

    test('随包的那份清单是真的：374 个文件、约 209 MB', () {
      final file = File('assets/voice/kokoro_files.json');
      expect(file.existsSync(), isTrue, reason: '清单必须随包带，运行时不该问接口');
      final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final m = KokoroManifest.fromJson(json);
      expect(m.files.length, 374);
      // 208,849,065 字节 ≈ 199 MiB ≈ 209 MB（十进制）。两种单位别混着写。
      expect(m.total, greaterThan(200 * 1000 * 1000));
      expect(m.total, lessThan(220 * 1000 * 1000));
      // 引擎真要的那几样必须在
      final names = m.files.map((f) => f.name).toSet();
      for (final need in <String>[
        'model.int8.onnx',
        'voices.bin',
        'tokens.txt',
        'lexicon-zh.txt',
        'tokens.txt',
      ]) {
        expect(names, contains(need));
      }
      expect(names.any((n) => n.startsWith('espeak-ng-data/')), isTrue);
      expect(names.any((n) => n.startsWith('dict/')), isTrue);
    });
  });
}
