import 'package:flutter_test/flutter_test.dart';
import 'package:moss/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 0.77.1 的回归：历史必须**两条路都写**。
///
/// 0.77.0 的逻辑是「文件写成 → 直接 return，prefs 只做异步镜像」。
/// 主人手机上文件层整层静默失败（`Directory.systemTemp` 指到了不可写目录），
/// 于是 prefs 一次都没被写过，退出重进就是初始界面。
/// 测试环境里文件层整层短路（`FLUTTER_TEST`），正好就是「文件写不成」那种情形。
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  List<Message> sample() => <Message>[
        Message('user', '第一句', at: DateTime(2026, 12, 11, 9)),
        Message('assistant', '回一句', at: DateTime(2026, 12, 11, 9, 1)),
        Message('user', '第二句', at: DateTime(2026, 12, 11, 9, 2)),
      ];

  test('文件层写不成时，prefs 也必须写到', () async {
    await ChatStore.save(sample());
    final sp = await SharedPreferences.getInstance();
    final rows = sp.getStringList('moss.history.v2');
    expect(rows, isNotNull, reason: '文件层失败时 prefs 必须兜住');
    expect(rows!.length, 3);
  });

  test('重开 App：load 能把 prefs 里的历史读回来', () async {
    await ChatStore.save(sample());
    final back = await ChatStore.load();
    expect(back.map((m) => m.content).toList(), <String>['第一句', '回一句', '第二句']);
    expect(back.first.role, 'user');
    expect(back.first.at, DateTime(2026, 12, 11, 9));
  });

  test('图片历史也能往返（prefs 装不下时退成纯文本，但正文不丢）', () async {
    await ChatStore.save(<Message>[
      Message('user', '看这张', imageBase64: 'aGVsbG8=', at: DateTime(2026, 12, 11, 10)),
    ]);
    final back = await ChatStore.load();
    expect(back.length, 1);
    expect(back.first.content, '看这张');
    expect(back.first.imageBase64, 'aGVsbG8=');
  });

  test('清空对话后 load 是空的，旧行不会自己爬回来', () async {
    await ChatStore.save(sample());
    await ChatStore.save(const <Message>[]);
    expect(await ChatStore.load(), isEmpty);
  });

  test('存档单独一份：清空之后还能 loadArchive 找回来', () async {
    await ChatStore.archive(sample());
    await ChatStore.save(const <Message>[]);
    expect(await ChatStore.load(), isEmpty);
    final archived = await ChatStore.loadArchive();
    expect(archived.map((m) => m.content).toList(), <String>['第一句', '回一句', '第二句']);
  });

  test('体检：报出 prefs 里几条、游标多少', () async {
    await ChatStore.save(sample());
    await ChatStore.saveCursor(2);
    final lines = await ChatStore.diagnose();
    final joined = lines.join('\n');
    expect(joined, contains('prefs 里的历史：3 条'));
    expect(joined, contains('prefs 里的游标：2'));
    expect(joined, contains('history.json'));
  });
}
