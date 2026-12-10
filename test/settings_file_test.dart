import 'package:flutter/services.dart' show ByteData, PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:moss/ui/skin.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('通道断了的报错翻译成人话', () {
    final String msg = describeSaveError(
      PlatformException(
        code: 'channel-error',
        message: 'Unable to establish connection on channel: '
            '"dev.flutter.pigeon.shared_preferences_android.'
            'SharedPreferencesApi.getAll", null, null',
      ),
    );
    expect(msg, contains('存储服务没连上'));
    expect(msg, contains('不会丢'));
    // 别把 Pigeon 的类名/通道名甩给主人
    expect(msg, isNot(contains('pigeon')));
    expect(msg, isNot(contains('channel')));
  });

  test('认不出的异常原样给，不假装懂', () {
    expect(describeSaveError(StateError('磁盘满了')), contains('磁盘满了'));
  });

  test('prefs 通道整个断掉时，load 不崩、退回默认值', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'moss.settings.v3': '{"apiKey":"sk-old","model":"m1"}',
    });
    const String channel =
        'dev.flutter.pigeon.shared_preferences_android.SharedPreferencesApi.getAll';
    // 模拟 0.73 现场：那条 channel 没有人应答
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(channel, (ByteData? message) async => null);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(channel, null);
    });

    final Settings s = await Settings.load();
    // 读不到就用出厂值起来，绝不能把异常抛到界面上
    expect(s, isNotNull);
    expect(s.persona, isNotEmpty);
    expect(s.skin, MossSkin.moss.id);
  });
}
