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

  test('the bossy persona upgrades to the level one', () async {
    SharedPreferences.setMockInitialValues({
      'moss.settings.v3': '{"persona":${_json(kPresetPersonaBoss)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, isNot(contains('没吃就去吃')));
    expect(s.persona, isNot(contains('占有欲')));
  });

  test('the shipped persona keeps the power direction flat', () {
    // 「总」只在她自己那摊上；对主人平视，不评价、不审批。
    expect(kPresetPersona, contains('「总」是说你自己那一摊'));
    expect(kPresetPersona, contains('对他不是上下级'));
    expect(kPresetPersona, contains('不评价他的人，只评价事'));
    // 推荐不是想要——不然她会变成向主人要东西的那一方。
    expect(kPresetPersona, contains('是推荐，不是你想要'));
    // 具体歌名书名记不清就别点：这类"显得有品味"的细节最经不起追问。
    expect(kPresetPersona, contains('记不清具体歌名书名就别点'));
    expect(kPresetPersona, isNot(contains('命令式')));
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
