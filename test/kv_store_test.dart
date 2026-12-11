import 'package:flutter_test/flutter_test.dart';
import 'package:moss/settings/kv_store.dart';
import 'package:moss/settings/settings_file.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 0.79.0 的统一修法：所有"要活过重启"的小数据都走 KvStore。
///
/// 这条通道（SharedPreferences）在主人手机上是会整条断掉的，
/// 断的时候不报错。这一组盯：文件在时不怕通道断；老数据只在通道里时能迁过来。
void main() {
  late Map<String, String> disk;

  setUp(() {
    disk = <String, String>{};
    KvStore.reader = (String name) async => disk[name];
    KvStore.writer = (String name, String json) async {
      disk[name] = json;
      return const SettingsWriteResult(SettingsStore.data, 'memory');
    };
    KvStore.prefsLoader = null;
  });

  tearDown(() {
    KvStore.reader = readNamedJson;
    KvStore.writer = writeNamedJson;
    KvStore.prefsLoader = null;
  });

  test('通道断了也能存能读（全靠文件）', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    KvStore.prefsLoader = () async => throw StateError('通道断了');

    expect(await KvStore.setString('moss.skills.v1', '{"a":1}'), isTrue);
    expect(await KvStore.getString('moss.skills.v1'), '{"a":1}');
    expect(disk.containsKey('kv/moss.skills.v1.json'), isTrue);
  });

  test('文件在、通道也在：两条都写', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await KvStore.setString('moss.usages.v1', 'x');
    final SharedPreferences sp = await SharedPreferences.getInstance();
    expect(sp.getString('moss.usages.v1'), 'x');
    expect(disk.containsKey('kv/moss.usages.v1.json'), isTrue);
  });

  test('老数据只在通道里：读到就迁进文件', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'moss.footprints.v1': '[{"a":1}]',
    });
    expect(await KvStore.getString('moss.footprints.v1'), '[{"a":1}]');
    // 迁移是异步排的，给它一拍
    await Future<void>.delayed(Duration.zero);
    expect(disk.containsKey('kv/moss.footprints.v1.json'), isTrue);
  });

  test('删了就真的没了，不会被旧数据顶回来', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await KvStore.setString('moss.schedules.v1', 'one');
    await KvStore.remove('moss.schedules.v1');
    expect(await KvStore.getString('moss.schedules.v1'), isNull);
    final SharedPreferences sp = await SharedPreferences.getInstance();
    expect(sp.getString('moss.schedules.v1'), isNull);
  });

  test('字符串列表也能来回', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await KvStore.setStringList('moss.list', <String>['a', 'b']);
    expect(await KvStore.getStringList('moss.list'), <String>['a', 'b']);
  });

  test('键名转文件名：只留安全字符', () async {
    expect(KvStore.fileName('moss.memory.v1'), 'kv/moss.memory.v1.json');
    expect(KvStore.fileName('a/b c'), 'kv/a_b_c.json');
  });
}
