import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:moss/settings/settings_file.dart';
import 'package:moss/ui/skin.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 模拟 0.73 现场：那条 Pigeon 通道没人应答。
Future<SharedPreferences> _deadPrefs() async => throw PlatformException(
      code: 'channel-error',
      message: 'Unable to establish connection on channel: '
          '"dev.flutter.pigeon.shared_preferences_android.'
          'SharedPreferencesApi.getAll", null, null',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => Settings.prefsLoader = null);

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

  test('prefs 整个断掉时，load 不崩、退回默认值', () async {
    Settings.prefsLoader = _deadPrefs;
    final Settings s = await Settings.load();
    // 读不到就用出厂值起来，绝不能把异常抛到界面上
    expect(s.persona, isNotEmpty);
    expect(s.skin, MossSkin.moss.id);
  });

  test('prefs 活着时保存算「存住了」', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SettingsWriteResult r = await Settings(
      baseUrl: 'https://a/v1',
      apiKey: 'k',
      model: 'm',
      persona: 'p',
    ).save();
    expect(r.store, SettingsStore.data);
    final sp = await SharedPreferences.getInstance();
    expect(sp.getString('moss.settings.v3'), isNotNull);
  });

  test('两条路都断了：save 不抛，只报告没存住（界面照常能用）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // 文件那层在 flutter test 里本来就短路，再把 prefs 这条线也掐掉
    Settings.prefsLoader = _deadPrefs;

    final Settings s = Settings(
      baseUrl: 'https://b/v1',
      apiKey: 'k2',
      model: 'm2',
      persona: 'p',
    );
    final SettingsWriteResult r = await s.save();
    // 关键：不抛异常（0.74 就是在这抛了，导致改完等于白改）
    expect(r.store, SettingsStore.none);
    expect(r.detail, isNotEmpty);
    // 内存里那份配置照旧可用
    expect(s.baseUrl, 'https://b/v1');
  });
}
