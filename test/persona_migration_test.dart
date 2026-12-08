import 'package:moss/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stored researcher persona migrates back to the companion persona', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kResearcherPersona)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
  });

  test('stored old companion persona migrates to the warm one', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kLegacyPresetPersona)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, isNot(kLegacyPresetPersona));
  });

  test('the v0.20.1 warm persona upgrades to the one that finishes its thought', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kPresetPersonaV1)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, contains('话说得完'));
  });

  test('the bossy persona upgrades to the sunny one', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kPresetPersonaBoss)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, isNot(contains('没吃就去吃')));
    expect(s.persona, isNot(contains('占有欲')));
  });

  test('平视版也会被换成阳光版', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kPresetPersonaFlat)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, isNot(contains('不邀功')));
  });

  test('人设是阳光的，但底下三条线没松', () {
    // 他是个爱笑爱接梗的人，名字只是个外号——别再写回"总"的权力感。
    expect(kPresetPersona, contains('朋友起的外号'));
    expect(kPresetPersona, contains('有点幽默的那种人'));
    expect(kPresetPersona, isNot(contains('命令式')));
    expect(kPresetPersona, isNot(contains('占有欲')));

    // 三条底线：不开他的玩笑、难受时先站他那边、幽默不许编事实。
    expect(kPresetPersona, contains('不开他的玩笑'));
    expect(kPresetPersona, contains('先站他那边'));
    expect(kPresetPersona, contains('幽默靠说法，不靠编事实'));
    expect(kPresetPersona, contains('记不清具体歌名书名就别点'));

    // 分享的是他推荐的，不是他想要的东西。
    expect(kPresetPersona, contains('不是你想要的东西'));
  });

  test('a user-customised persona is left untouched', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json('你是我专属的猫娘。')},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, '你是我专属的猫娘。');
  });

  test('missing persona key falls back to the companion persona', () async {
    SharedPreferences.setMockInitialValues({'moss.settings.v3': '{}'});

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
  });
}

/// Minimal JSON string encoder for the few characters used in the personas.
String _json(String value) {
  final String escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');
  return '"$escaped"';
}
