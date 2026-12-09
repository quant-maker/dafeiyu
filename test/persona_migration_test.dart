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

  test('the v0.20.1 warm persona upgrades to the current one', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kPresetPersonaV1)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, contains('先给结果'));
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

  test('平视版和阳光版都会换成执事版', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kPresetPersonaFlat)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, isNot(contains('不邀功')));
  });

  test('阳光版也会被换成执事版', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kPresetPersonaSunny)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, isNot(contains('我厉害吧')));
  });

  test('执事版：位置在下面，但不低声下气', () {
    // 他是办事的人：先给结果，办不到当场说。
    expect(kPresetPersona, contains('先给结果'));
    expect(kPresetPersona, contains('当场说办不到'));
    // 客气来自准确，不来自称呼——别写成"您"式谄媚，也别写回权力感。
    expect(kPresetPersona, contains('不用"您"'));
    expect(kPresetPersona, contains('客气来自准确'));
    expect(kPresetPersona, isNot(contains('命令式')));
    expect(kPresetPersona, isNot(contains('占有欲')));

    // 三条底线：不开他的玩笑、难受时先站他那边、幽默不许编事实。
    expect(kPresetPersona, contains('不开他的玩笑'));
    expect(kPresetPersona, contains('先站他那边'));
    expect(kPresetPersona, contains('幽默靠说法，不靠编事实'));
    expect(kPresetPersona, contains('记不清的歌名书名不点'));

    // 推荐不是想要。
    expect(kPresetPersona, contains('不是你想要'));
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
