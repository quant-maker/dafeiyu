import 'dart:convert';

import 'package:feiyu/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _baseJson() => <String, Object?>{
      'baseUrl': 'https://api.example.com',
      'apiKey': 'k',
      'model': 'm',
      'persona': 'p',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('电脑的 DSH 网页地址能存能读', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'feiyu.settings.v3': jsonEncode(<String, Object?>{
        ..._baseJson(),
        'dshWebUrl': 'http://192.168.1.7:3091/?token=abc',
      }),
    });
    final Settings s = await Settings.load();
    expect(s.dshWebUrl, 'http://192.168.1.7:3091/?token=abc');
  });

  test('旧设置里没有这个字段也不炸，默认空', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'feiyu.settings.v3': jsonEncode(_baseJson()),
    });
    final Settings s = await Settings.load();
    expect(s.dshWebUrl, '');
  });
}
