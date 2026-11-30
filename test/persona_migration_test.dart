import 'package:feiyu/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stored researcher persona migrates back to the companion persona', () async {
    SharedPreferences.setMockInitialValues({
      'feiyu.settings.v3': '{"persona":${_json(kResearcherPersona)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
  });

  test('stored old companion persona migrates to the warm one', () async {
    SharedPreferences.setMockInitialValues({
      'feiyu.settings.v3': '{"persona":${_json(kLegacyPresetPersona)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, isNot(kLegacyPresetPersona));
  });

  test('the v0.20.1 warm persona upgrades to the one that finishes its thought', () async {
    SharedPreferences.setMockInitialValues({
      'feiyu.settings.v3': '{"persona":${_json(kPresetPersonaV1)},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, kPresetPersona);
    expect(s.persona, contains('话说得完'));
  });

  test('a user-customised persona is left untouched', () async {
    SharedPreferences.setMockInitialValues({
      'feiyu.settings.v3': '{"persona":${_json('你是我专属的猫娘。')},'
          '"baseUrl":"https://x/v1","apiKey":"k","model":"m"}',
    });

    final Settings s = await Settings.load();
    expect(s.persona, '你是我专属的猫娘。');
  });

  test('missing persona key falls back to the companion persona', () async {
    SharedPreferences.setMockInitialValues({'feiyu.settings.v3': '{}'});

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
